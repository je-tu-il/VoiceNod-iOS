import AVFoundation
import EventKit
import SwiftUI
import UIKit

struct Settings: Codable, Equatable {
    var destination = Destination.obsidian
    var obsidian = ObsidianSettings()
    var voiceRouting = true
    var locale = "fr-FR"
    var stopOnSilence = false
    var silence = 3.0
    var speakResult = true
    var phone = ""
    var nodThreshold = 1.1
    var requiredNods = 1
    var touchpad = true
    var bluetoothTap = false
    var lockedScreen = false
}

struct Note: Codable, Identifiable, Equatable {
    var id = UUID()
    var date = Date()
    var text: String
    var destination: Destination
    var detail = ""
    var done = false
}

struct SharePayload: Identifiable { let id = UUID(); let items: [Any] }

enum DeliveryError: LocalizedError {
    case locked(String), remindersDenied, cannotOpen(String)
    var errorDescription: String? {
        switch self {
        case .locked(let d): "En attente : ouvrez VoiceNod pour terminer l'envoi vers \(d)."
        case .remindersDenied: "Accès refusé : autorisez Rappels dans Réglages iOS › VoiceNod."
        case .cannotOpen(let d): "\(d) n'a pas pu s'ouvrir."
        }
    }
}

@MainActor
final class AppModel: ObservableObject {
    static let shared = AppModel()
    enum Phase { case idle, starting, listening, working }
    enum Tab: Hashable { case dictate, notes, chess, glasses, settings }

    @Published private(set) var phase = Phase.idle
    @Published var tab = Tab.dictate
    @Published var transcript = ""
    @Published var status = "Prêt."
    @Published private(set) var notes: [Note] = []
    @Published private(set) var handsFree = false
    @Published var share: SharePayload?
    @Published var settings: Settings { didSet { if settings != oldValue { settingsChanged(from: oldValue) } } }

    let link = GlassesLink()
    let speaker = Speaker()
    let chess = ChessBridge()
    private let dictation = Dictation()
    private let tapCatcher = TapCatcher()
    private let reminders = EKEventStore()
    private var forChess = false
    private var notesURL: URL { URL.applicationSupportDirectory.appendingPathComponent("notes.json") }

    private init() {
        settings = UserDefaults.standard.data(forKey: "settings")
            .flatMap { try? JSONDecoder().decode(Settings.self, from: $0) } ?? Settings()
        notes = (try? Data(contentsOf: notesURL)).flatMap { try? JSONDecoder().decode([Note].self, from: $0) } ?? []
        dictation.onPartial = { [weak self] in self?.transcript = $0 }
        dictation.onFinish = { [weak self] text, alts in self?.finished(text, alts) }
        link.onNod = { [weak self] in self?.trigger() }
        link.onTap = { [weak self] in self?.trigger() }
        tapCatcher.onTap = { [weak self] in self?.trigger() }
        speaker.onIdle = { [weak self] in self?.releaseAudio() }
        chess.model = self
        applyGesture()
    }

    // MARK: Déclencheurs

    /// Hochement, tap, raccourci : lance ou termine la dictée, ou écoute un coup d'échecs.
    func trigger() {
        if tab == .chess, UIApplication.shared.applicationState == .active { chess.pressVoice() } else { toggle() }
    }

    func toggle() {
        switch phase {
        case .idle: begin(chess: false)
        case .listening: dictation.stop(); phase = .working
        default: break
        }
    }

    func startIfIdle() {
        tab = .dictate
        if phase == .idle { begin(chess: false) }
    }

    func begin(chess: Bool) {
        guard phase == .idle else { if chess { self.chess.deliver([]) }; return }
        phase = .starting
        forChess = chess
        if !chess { transcript = ""; status = "Ouverture du micro…" }
        speaker.hush()
        tapCatcher.stop()
        var options = Dictation.Options(locale: settings.locale)
        if chess {
            options.locale = "fr-FR"
            options.silence = 1.2
            options.hints = ChessBridge.hints
        } else if settings.stopOnSilence {
            options.silence = settings.silence
        }
        Task {
            do {
                try await dictation.start(options)
                phase = .listening
                speaker.beepStart()
                if !chess { status = "Micro : \(Dictation.inputName)" }
            } catch {
                phase = .idle
                status = error.localizedDescription
                speaker.beepError()
                if chess { self.chess.deliver([]) }
                releaseAudio()
            }
        }
    }

    func stopListening() { if phase == .listening { dictation.stop(); phase = .working } }

    private func finished(_ text: String, _ alternatives: [String]) {
        speaker.beepStop()
        if forChess {
            phase = .idle
            chess.deliver(alternatives.isEmpty ? (text.isEmpty ? [] : [text]) : alternatives)
            releaseAudio()
            return
        }
        guard !text.isEmpty else {
            phase = .idle
            status = "Rien n'a été entendu."
            releaseAudio()
            return
        }
        phase = .working
        transcript = text
        let route = settings.voiceRouting ? VoiceRouter.parse(text) : (nil, text)
        // Gardée dans l'app avant tout envoi : une dictée n'est jamais perdue.
        let note = Note(text: route.1, destination: route.0 ?? settings.destination)
        notes.insert(note, at: 0)
        saveNotes()
        Task {
            await deliver(note.id, to: note.destination)
            phase = .idle
            if !speaker.isSpeaking { releaseAudio() }
        }
    }

    /// Rend le micro et le son aux autres apps, ou remet le guetteur de tap en place.
    private func releaseAudio() {
        guard phase == .idle, !dictation.keepWarm else { return }
        Task {
            try? await Task.sleep(for: .milliseconds(600))   // laisse finir le bip
            guard phase == .idle, !dictation.keepWarm, !speaker.isSpeaking else { return }
            if handsFree, settings.bluetoothTap {
                tapCatcher.start()
            } else {
                try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            }
        }
    }

    // MARK: Envoi

    func deliver(_ id: UUID, to destination: Destination) async {
        guard let i = notes.firstIndex(where: { $0.id == id }) else { return }
        notes[i].destination = destination
        let text = notes[i].text, date = notes[i].date
        var detail: String, done = true
        do { detail = try await send(text, date: date, to: destination) } catch {
            detail = error.localizedDescription
            done = false
        }
        guard let j = notes.firstIndex(where: { $0.id == id }) else { return }
        notes[j].detail = detail
        notes[j].done = done
        saveNotes()
        status = detail
        if !done { speaker.beepError() }
        if settings.speakResult, UIApplication.shared.applicationState != .active || !destination.needsScreen {
            speaker.say(done ? "C'est noté." : "Envoi impossible, la note est gardée dans l'application.")
        }
    }

    private func send(_ text: String, date: Date, to destination: Destination) async throws -> String {
        if destination.needsScreen, UIApplication.shared.applicationState != .active {
            throw DeliveryError.locked(destination.title)
        }
        let phone = settings.phone.filter(\.isNumber)
        let encoded = text.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
        switch destination {
        case .obsidian:
            let options = settings.obsidian
            let path = try await Task.detached { try ObsidianVault.save(text, settings: options, date: date) }.value
            return "Ajouté dans Obsidian : \(path)"
        case .file:
            let line = ObsidianVault.render("- {date} {heure} {texte}", text: text, date: date)
            try ObsidianVault.append(line, to: URL.documentsDirectory.appendingPathComponent("VoiceNod.md"))
            return "Ajouté dans Fichiers › VoiceNod › VoiceNod.md"
        case .clipboard:
            UIPasteboard.general.string = text
            return "Copié"
        case .reminder:
            return try await addReminder(text)
        case .whatsapp:
            try await open("https://wa.me/\(phone)?text=\(encoded)", destination)
            return "WhatsApp ouvert : touchez Envoyer"
        case .sms:
            try await open("sms:\(phone.isEmpty ? "" : "+" + phone)&body=\(encoded)", destination)
            return "Messages ouvert : touchez Envoyer"
        case .mail:
            try await open("mailto:?subject=Note%20dict%C3%A9e&body=\(encoded)", destination)
            return "Mail ouvert : touchez Envoyer"
        case .share:
            share = SharePayload(items: [text])
            return "Feuille de partage ouverte"
        }
    }

    private func open(_ string: String, _ destination: Destination) async throws {
        guard let url = URL(string: string), await UIApplication.shared.open(url) else {
            throw DeliveryError.cannotOpen(destination.title)
        }
    }

    private func addReminder(_ text: String) async throws -> String {
        guard try await reminders.requestFullAccessToReminders() else { throw DeliveryError.remindersDenied }
        let r = EKReminder(eventStore: reminders)
        r.title = text
        r.calendar = reminders.defaultCalendarForNewReminders()
        var when = ""
        let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue)
        if let due = detector?.firstMatch(in: text, range: NSRange(text.startIndex..., in: text))?.date, due > .now {
            r.dueDateComponents = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: due)
            r.addAlarm(EKAlarm(absoluteDate: due))
            when = " pour le " + due.formatted(date: .abbreviated, time: .shortened)
        }
        try reminders.save(r, commit: true)
        return "Rappel créé" + when
    }

    func delete(_ offsets: IndexSet) { notes.remove(atOffsets: offsets); saveNotes() }

    private func saveNotes() {
        do {
            try FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
            // Lisible aussi écran verrouillé, sinon une dictée faite téléphone en poche échouerait.
            try JSONEncoder().encode(notes).write(to: notesURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        } catch { status = "Historique non enregistré : \(error.localizedDescription)" }
    }

    // MARK: Mains libres

    func setHandsFree(_ on: Bool) {
        handsFree = on
        UIApplication.shared.isIdleTimerDisabled = on
        if on {
            link.start()
            Task {
                do {
                    try await Dictation.requestPermissions()
                    try await applyAudioMode()
                } catch { status = error.localizedDescription }
            }
        } else {
            link.stop()
            tapCatcher.stop()
            Task { try? await dictation.setKeepWarm(false); releaseAudio() }
        }
    }

    private func applyAudioMode() async throws {
        guard handsFree else { return }
        if settings.lockedScreen { tapCatcher.stop() }
        try await dictation.setKeepWarm(settings.lockedScreen)
        guard !settings.lockedScreen, phase == .idle else { return }
        if settings.bluetoothTap { tapCatcher.start() } else { tapCatcher.stop() }
    }

    private func applyGesture() {
        link.detector.threshold = settings.nodThreshold
        link.detector.requiredNods = settings.requiredNods
        link.useTouchpad = settings.touchpad
    }

    private func settingsChanged(from old: Settings) {
        if let data = try? JSONEncoder().encode(settings) { UserDefaults.standard.set(data, forKey: "settings") }
        applyGesture()
        guard handsFree else { return }
        if old.touchpad != settings.touchpad { link.stop(); link.start() }
        if old.lockedScreen != settings.lockedScreen || old.bluetoothTap != settings.bluetoothTap {
            Task { do { try await applyAudioMode() } catch { status = error.localizedDescription } }
        }
    }

    func handle(_ url: URL) {
        let parts = URLComponents(url: url, resolvingAgainstBaseURL: false)
        if parts?.queryItems?.contains(where: { $0.name == "metaWearablesAction" }) == true {
            link.handle(url)
        } else if url.host() == "dicter" {
            startIfIdle()
        }
    }
}
