import AVFoundation
import Speech

/// Passe les tampons du micro (fil audio) à la requête de reconnaissance en cours.
private final class AudioSink: @unchecked Sendable {
    private let lock = NSLock()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    func set(_ r: SFSpeechAudioBufferRecognitionRequest?) { lock.lock(); request = r; lock.unlock() }
    func append(_ b: AVAudioPCMBuffer) { lock.lock(); let r = request; lock.unlock(); r?.append(b) }
}

enum DictationError: LocalizedError {
    case micDenied, speechDenied, unavailable, noInput
    var errorDescription: String? {
        switch self {
        case .micDenied: "Micro refusé : autorisez-le dans Réglages iOS › VoiceNod."
        case .speechDenied: "Reconnaissance vocale refusée : autorisez-la dans Réglages iOS › VoiceNod."
        case .unavailable: "La reconnaissance vocale n'est pas disponible pour cette langue en ce moment."
        case .noInput: "Aucun micro disponible (appel en cours ?)."
        }
    }
}

/// Micro (lunettes en Bluetooth si connectées, sinon iPhone) → texte.
@MainActor
final class Dictation {
    struct Options {
        var locale = "fr-FR"
        /// Arrêt après ce silence, en secondes ; `nil` = seulement sur geste ou bouton.
        var silence: Double?
        var hints: [String] = []
    }

    var onPartial: (String) -> Void = { _ in }
    /// Texte final et variantes proposées par iOS (utile pour les coups d'échecs).
    var onFinish: (String, [String]) -> Void = { _, _ in }
    /// Micro gardé ouvert entre deux dictées : seul moyen de démarrer écran verrouillé.
    private(set) var keepWarm = false
    private(set) var isRecording = false

    private var engine: AVAudioEngine?
    private let sink = AudioSink()
    private var recognizer: SFSpeechRecognizer?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var assembler = TranscriptAssembler()
    private var alternatives: [String] = []
    private var options = Options()
    private var generation = 0
    private var restarts = 0
    private var finishing = false
    private var lastChange = Date()
    private var watchdog: Task<Void, Never>?

    init() {
        let nc = NotificationCenter.default
        nc.addObserver(forName: .AVAudioEngineConfigurationChange, object: nil, queue: .main) { [weak self] note in
            let changed = note.object as AnyObject?
            MainActor.assumeIsolated { self?.engineChanged(changed) }
        }
        nc.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            MainActor.assumeIsolated { self?.interrupted(began: raw == AVAudioSession.InterruptionType.began.rawValue) }
        }
    }

    static func requestPermissions() async throws {
        guard await AVAudioApplication.requestRecordPermission() else { throw DictationError.micDenied }
        let status: SFSpeechRecognizerAuthorizationStatus = await withCheckedContinuation { c in
            SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0) }
        }
        guard status == .authorized else { throw DictationError.speechDenied }
    }

    static var inputName: String {
        AVAudioSession.sharedInstance().currentRoute.inputs.first?.portName ?? "aucun"
    }

    func setKeepWarm(_ on: Bool) async throws {
        keepWarm = on
        if on {
            try await Self.requestPermissions()
            try await openMic()
        } else if !isRecording, !finishing {
            closeMic()
        }
    }

    func start(_ options: Options) async throws {
        guard !isRecording, !finishing else { return }
        try await Self.requestPermissions()
        guard let r = SFSpeechRecognizer(locale: Locale(identifier: options.locale)), r.isAvailable else {
            throw DictationError.unavailable
        }
        recognizer = r
        self.options = options
        assembler = TranscriptAssembler()
        alternatives = []
        restarts = 0
        try await openMic()
        isRecording = true
        lastChange = Date()
        newRequest()
        watch()
    }

    func stop() {
        guard isRecording else { return }
        isRecording = false
        finishing = true
        watchdog?.cancel()
        sink.set(nil)
        request?.endAudio()
        let g = generation
        Task { [weak self] in          // iOS n'envoie pas toujours de résultat final
            try? await Task.sleep(for: .seconds(2.5))
            guard let self, self.finishing, self.generation == g else { return }
            self.finish()
        }
    }

    // MARK: Micro

    private func openMic() async throws {
        if let engine, engine.isRunning { return }
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .default,
                                options: [.allowBluetoothHFP, .allowBluetoothA2DP, .defaultToSpeaker])
        try session.setActive(true)
        if let glasses = session.availableInputs?.first(where: { $0.portType == .bluetoothHFP }) {
            try? session.setPreferredInput(glasses)
            // La bascule Bluetooth vers le micro prend un instant ; avant, le format est faux.
            for _ in 0..<15 where session.currentRoute.inputs.first?.portType != .bluetoothHFP {
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
        try startEngine()
    }

    private func startEngine() throws {
        let e = AVAudioEngine()
        let format = e.inputNode.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { throw DictationError.noInput }
        Self.installTap(on: e.inputNode, format: format, sink: sink)
        e.prepare()
        try e.start()
        engine = e
    }

    /// Hors du MainActor : ce bloc est appelé par le fil audio temps réel.
    private nonisolated static func installTap(on node: AVAudioInputNode, format: AVAudioFormat, sink: AudioSink) {
        node.installTap(onBus: 0, bufferSize: 2048, format: format) { buffer, _ in sink.append(buffer) }
    }

    func closeMic() {
        guard let e = engine else { return }
        engine = nil
        e.inputNode.removeTap(onBus: 0)
        e.stop()
    }

    private func engineChanged(_ object: AnyObject?) {
        guard let e = engine, object === e else { return }
        closeMic()
        guard isRecording || keepWarm else { return }
        Task {
            try? await Task.sleep(for: .milliseconds(300))
            guard engine == nil, isRecording || keepWarm else { return }
            do { try startEngine() } catch { if isRecording { stop() } }
        }
    }

    private func interrupted(began: Bool) {
        if began {
            if isRecording { stop() }
            closeMic()
        } else if keepWarm {
            Task { try? await openMic() }
        }
    }

    // MARK: Reconnaissance

    private func newRequest() {
        guard let recognizer else { return }
        generation += 1
        let g = generation
        let r = SFSpeechAudioBufferRecognitionRequest()
        r.shouldReportPartialResults = true
        r.addsPunctuation = options.hints.isEmpty
        r.taskHint = options.hints.isEmpty ? .dictation : .search
        r.contextualStrings = options.hints
        // Sur l'appareil quand c'est possible : privé, hors ligne et sans limite d'une minute.
        r.requiresOnDeviceRecognition = recognizer.supportsOnDeviceRecognition
        request = r
        task = Self.recognize(recognizer, r) { [weak self] piece, alts, ended, final, failed in
            Task { @MainActor in
                self?.received(g, piece: piece, alts: alts, ended: ended, final: final, failed: failed)
            }
        }
        sink.set(r)
    }

    private nonisolated static func recognize(
        _ recognizer: SFSpeechRecognizer, _ request: SFSpeechAudioBufferRecognitionRequest,
        _ handler: @escaping @Sendable (String?, [String], Bool, Bool, Bool) -> Void
    ) -> SFSpeechRecognitionTask {
        recognizer.recognitionTask(with: request) { result, error in
            handler(result?.bestTranscription.formattedString,
                    result?.transcriptions.map(\.formattedString) ?? [],
                    result?.speechRecognitionMetadata != nil,
                    result?.isFinal ?? false, error != nil)
        }
    }

    private func received(_ g: Int, piece: String?, alts: [String], ended: Bool, final: Bool, failed: Bool) {
        guard g == generation, isRecording || finishing else { return }
        if let piece {
            let before = assembler.text
            assembler.update(piece, segmentEnded: ended, isFinal: final)
            if !alts.isEmpty { alternatives = alts }
            if assembler.text != before {
                lastChange = Date()
                restarts = 0
                onPartial(assembler.text)
            }
        }
        guard final || failed else { return }
        if finishing {
            finish()
        } else if restarts < 5 {       // coupure d'iOS en pleine dictée : on enchaîne
            restarts += 1
            assembler.seal()
            sink.set(nil)
            newRequest()
        } else {
            stop()
        }
    }

    private func watch() {
        watchdog?.cancel()
        watchdog = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(200))
                guard let self, self.isRecording, !Task.isCancelled else { return }
                let quiet = Date().timeIntervalSince(self.lastChange)
                if self.assembler.text.isEmpty {
                    if quiet > 10 { self.stop() }
                } else if let limit = self.options.silence, quiet > limit {
                    self.stop()
                }
            }
        }
    }

    private func finish() {
        finishing = false
        generation += 1
        task?.cancel()
        task = nil
        request = nil
        if !keepWarm { closeMic() }
        onFinish(assembler.text, alternatives)
    }
}
