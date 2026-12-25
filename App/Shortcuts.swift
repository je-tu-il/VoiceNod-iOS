import AppIntents

/// « Dis Siri, dicter avec VoiceNod », bouton Action, app Raccourcis.
struct DictateIntent: AppIntent {
    static let title: LocalizedStringResource = "Dicter une note"
    static let description = IntentDescription("Ouvre VoiceNod et démarre la dictée.")
    static let openAppWhenRun = true

    @MainActor func perform() async throws -> some IntentResult {
        AppModel.shared.startIfIdle()
        return .result()
    }
}

struct VoiceNodShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: DictateIntent(),
                    phrases: ["Dicter avec \(.applicationName)", "Nouvelle note \(.applicationName)"],
                    shortTitle: "Dicter", systemImageName: "mic")
    }
}
