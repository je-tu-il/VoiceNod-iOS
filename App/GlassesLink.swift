import Foundation
import MWDATCore
import MWDATInputs
import MWDATMotion
import Security

/// Lien avec les lunettes par le SDK Meta : capteur de mouvement et pavé tactile.
@MainActor
final class GlassesLink: ObservableObject {
    @Published private(set) var registration = "…"
    @Published private(set) var isRegistered = false
    @Published private(set) var device = "Aucune paire vue"
    @Published private(set) var session = "arrêtée"
    @Published private(set) var motion = "arrêté"
    @Published private(set) var inputs = "arrêté"
    @Published private(set) var pitch = 0.0
    @Published private(set) var peak = 0.0
    @Published private(set) var samples = 0
    @Published private(set) var nods = 0
    @Published private(set) var log: [String] = []

    var detector = NodDetector()
    var useTouchpad = true
    var onNod: () -> Void = {}
    var onTap: () -> Void = {}

    private var runner: Task<Void, Never>?
    private var lastUI = Date.distantPast
    private(set) var configured = false

    func configure() {
        guard !configured else { return }
        do {
            try Wearables.configure()
            configured = true
        } catch {
            registration = "SDK Meta non démarré"
            note("SDK Meta : \(String(reflecting: error)) — trousseau : \(Self.keychainStatus())")
            return
        }
        Task { [weak self] in
            for await state in Wearables.shared.registrationStateStream() {
                guard let self else { return }
                self.isRegistered = state == .registered
                self.registration = switch state {
                case .registered: "associée"
                case .registering: "en cours…"
                case .available: "à associer"
                case .unavailable: "indisponible (app Meta AI ?)"
                @unknown default: "inconnue"
                }
                self.note("Association : \(self.registration)")
            }
        }
        Task { [weak self] in
            while let self {
                self.refreshDevice()
                try? await Task.sleep(for: .seconds(3))
            }
        }
    }

    /// Le SDK range ses clés dans le trousseau : s'il est inaccessible, rien ne démarre.
    private static func keychainStatus() -> String {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                    kSecAttrAccount as String: "voicenod-test", kSecValueData as String: Data([1])]
        SecItemDelete(query as CFDictionary)
        let status = SecItemAdd(query as CFDictionary, nil)
        SecItemDelete(query as CFDictionary)
        return status == errSecSuccess ? "accessible" : "erreur \(status)"
    }

    func register() {
        configure()   // nouvel essai si le démarrage avait échoué
        guard configured else { return }
        Task {
            do { try await Wearables.shared.startRegistration() } catch { note("Association : \(error.localizedDescription)") }
        }
    }
    func unregister() {
        guard configured else { return }
        Task {
            do { try await Wearables.shared.startUnregistration() } catch { note("Dissociation : \(error.localizedDescription)") }
        }
    }
    func handle(_ url: URL) {
        guard configured else { return }
        Task {
            do { _ = try await Wearables.shared.handleUrl(url) } catch { note("Retour Meta AI : \(error.localizedDescription)") }
        }
    }

    var isRunning: Bool { runner != nil }

    func start() {
        guard configured, runner == nil else { return }
        runner = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                if self.isRegistered { await self.runSession() } else { self.session = "app non associée" }
                try? await Task.sleep(for: .seconds(4))
            }
        }
    }

    func stop() {
        runner?.cancel()
        runner = nil
        session = "arrêtée"
        motion = "arrêté"
        inputs = "arrêté"
        pitch = 0
    }

    func resetPeak() { peak = 0 }

    // MARK: Session

    private func bestDevice() -> Device? {
        let all = Wearables.shared.devices.compactMap { Wearables.shared.deviceForIdentifier($0) }
        return all.first { $0.linkState == .connected } ?? all.first
    }

    private func refreshDevice() {
        guard let d = bestDevice() else { device = "Aucune paire vue"; return }
        let link = switch d.linkState {
        case .connected: "connectées"
        case .connecting: "connexion…"
        case .disconnected: "déconnectées"
        @unknown default: "?"
        }
        let text = "\(d.nameOrId()) — \(link)"
        if text != device { device = text }
    }

    private func runSession() async {
        guard let target = bestDevice() else { session = "aucune paire de lunettes"; return }
        var workers: [Task<Void, Never>] = []
        defer { workers.forEach { $0.cancel() } }
        do {
            let s = try Wearables.shared.createSession(deviceSelector: SpecificDeviceSelector(device: target.identifier))
            defer { s.stop() }
            let states = s.stateStream()
            let errors = s.errorStream()
            workers.append(Task { [weak self] in
                for await e in errors { self?.note("Session : \(e.description)") }
            })
            try s.start()
            var attached = false
            for await state in states {
                if Task.isCancelled { return }
                session = switch state {
                case .idle: "en attente"
                case .starting: "connexion…"
                case .started: "active"
                case .paused: "en pause"
                case .stopping: "arrêt…"
                case .stopped: "arrêtée"
                @unknown default: "?"
                }
                note("Session \(session)")
                if state == .started, !attached {
                    attached = true
                    workers.append(Task { [weak self] in await self?.runMotion(s) })
                    if useTouchpad { workers.append(Task { [weak self] in await self?.runInputs(s) }) }
                } else if state == .paused {
                    // Un tap peut mettre la session en pause : on la relance.
                    try? await Task.sleep(for: .seconds(1))
                    s.resume()
                } else if state == .stopped {
                    return
                }
            }
        } catch {
            if !Task.isCancelled { session = "échec" }
            note("Session : \(error.localizedDescription)")
        }
    }

    /// Le capteur peut refuser de démarrer juste après la connexion : on insiste.
    private func runMotion(_ s: DeviceSession) async {
        while !Task.isCancelled {
            do {
                guard let m = try s.addMotion(configuration: MotionConfiguration(samplingRate: .hz30)) else {
                    motion = "non proposé par ces lunettes"
                    note("Mouvement : capteur non proposé par ces lunettes")
                    try? await Task.sleep(for: .seconds(10))
                    continue
                }
                let token = m.errorPublisher.listen { [weak self] e in
                    let text = e.description
                    Task { @MainActor in self?.note("Mouvement : \(text)") }
                }
                detector.reset()
                let reader = Task { [weak self] in
                    for await sample in m.samples { self?.receive(sample) }
                }
                m.start()
                var failures = 0
                while !Task.isCancelled, failures < 4 {
                    try? await Task.sleep(for: .seconds(2))
                    if Task.isCancelled { break }
                    let state = m.state
                    motion = state == .started ? "actif" : state == .starting ? "démarrage…" : "arrêté"
                    if state == .stopped { failures += 1; m.start() } else if state == .started { failures = 0 }
                }
                reader.cancel()
                await token.cancel()
                try? s.removeMotion()
            } catch {
                motion = "refusé"
                note("Mouvement : \(error.localizedDescription)")
            }
            if !Task.isCancelled { try? await Task.sleep(for: .seconds(4)) }
        }
    }

    private func receive(_ sample: MotionSample) {
        guard sample.source != .neuralBand, let g = sample.gyroscope else { return }
        samples += 1
        let y = Double(g.y)
        if abs(y) > peak { peak = abs(y) }
        if Date().timeIntervalSince(lastUI) > 0.1 { pitch = y; lastUI = Date() }
        if detector.feed(t: Double(sample.timestampNs) / 1e9, x: Double(g.x), y: y, z: Double(g.z)) {
            nods += 1
            note("Hochement détecté")
            onNod()
        }
    }

    private func runInputs(_ s: DeviceSession) async {
        for _ in 0..<4 {
            if Task.isCancelled { return }
            do {
                guard let i = try s.addInputs(configuration: InputsConfiguration(sources: [.captouch, .actionButton], consumeBack: false)) else {
                    inputs = "non proposé par ces lunettes"
                    return
                }
                inputs = "actif"
                let token = i.errorPublisher.listen { [weak self] e in
                    let text = e.description
                    Task { @MainActor in self?.note("Pavé tactile : \(text)") }
                }
                for await event in i.events {
                    switch event {
                    case .select, .button:
                        note("Tap reçu")
                        onTap()
                    default: break
                    }
                }
                await token.cancel()
                try? s.removeInputs()
            } catch {
                note("Pavé tactile : \(error.localizedDescription)")
            }
            inputs = "arrêté"
            try? await Task.sleep(for: .seconds(4))
        }
    }

    func note(_ text: String) {
        log.insert("\(Date().formatted(date: .omitted, time: .standard))  \(text)", at: 0)
        if log.count > 120 { log.removeLast() }
    }
}
