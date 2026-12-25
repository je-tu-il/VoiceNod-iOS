import Foundation

struct ObsidianSettings: Codable, Equatable {
    enum Mode: String, Codable, CaseIterable, Identifiable {
        case daily, single, separate
        var id: String { rawValue }
        var title: String {
            switch self {
            case .daily: "Note du jour"
            case .single: "Un seul fichier"
            case .separate: "Une note par dictée"
            }
        }
    }
    var mode = Mode.daily
    var singleFile = "VoiceNod.md"
    var separateFolder = "VoiceNod"
    var template = "- {heure} {texte}"
    var vaultName = ""
}

enum VaultError: LocalizedError {
    case notChosen, accessLost, downloading(String), unreadable(String)
    var errorDescription: String? {
        switch self {
        case .notChosen: "Choisissez d'abord votre coffre Obsidian dans Réglages."
        case .accessLost: "L'accès au coffre a été perdu : re-sélectionnez-le dans Réglages."
        case .downloading(let f): "« \(f) » est en cours de téléchargement depuis iCloud. Réessayez dans un instant."
        case .unreadable(let f): "« \(f) » n'est pas lisible en texte : rien n'a été modifié."
        }
    }
}

/// Écrit directement dans les fichiers du coffre : pas besoin d'ouvrir Obsidian.
enum ObsidianVault {
    private static let bookmarkKey = "obsidianBookmark"

    static var isChosen: Bool { UserDefaults.standard.data(forKey: bookmarkKey) != nil }

    static func choose(_ url: URL) throws {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        UserDefaults.standard.set(try url.bookmarkData(), forKey: bookmarkKey)
    }

    /// Enregistre la dictée et renvoie le chemin relatif de la note touchée.
    static func save(_ text: String, settings: ObsidianSettings, date: Date = .now) throws -> String {
        guard let data = UserDefaults.standard.data(forKey: bookmarkKey) else { throw VaultError.notChosen }
        var stale = false
        guard let root = try? URL(resolvingBookmarkData: data, bookmarkDataIsStale: &stale) else { throw VaultError.accessLost }
        guard root.startAccessingSecurityScopedResource() else { throw VaultError.accessLost }
        defer { root.stopAccessingSecurityScopedResource() }
        if stale { try? choose(root) }

        let path = relativePath(settings: settings, root: root, date: date)
        let line = render(settings.mode == .separate ? "{texte}" : settings.template, text: text, date: date)
        try append(line, to: root.appendingPathComponent(path))
        return path
    }

    static func relativePath(settings: ObsidianSettings, root: URL, date: Date) -> String {
        let raw: String
        switch settings.mode {
        case .daily:
            let config = dailyConfig(root)
            raw = [config.folder, MomentFormat.string(config.format, date: date)].filter { !$0.isEmpty }.joined(separator: "/")
        case .single:
            raw = settings.singleFile
        case .separate:
            raw = settings.separateFolder + "/" + MomentFormat.string("YYYY-MM-DD HH[h]mm", date: date)
                + String(format: "m%02d", Calendar.current.component(.second, from: date))
        }
        return cleanPath(raw)
    }

    /// Reprend le dossier et le format réglés dans Obsidian (module « Notes quotidiennes »).
    static func dailyConfig(_ root: URL) -> (folder: String, format: String) {
        let url = root.appendingPathComponent(".obsidian/daily-notes.json")
        let json = (try? Data(contentsOf: url)).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
        let format = json?["format"] as? String ?? ""
        return (json?["folder"] as? String ?? "", format.isEmpty ? "YYYY-MM-DD" : format)
    }

    static func cleanPath(_ raw: String) -> String {
        var parts = raw.split(separator: "/").map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && $0 != "." && $0 != ".." }
        if parts.isEmpty { parts = ["VoiceNod"] }
        let path = parts.joined(separator: "/")
        return path.lowercased().hasSuffix(".md") ? path : path + ".md"
    }

    static func render(_ template: String, text: String, date: Date) -> String {
        let t = template.contains("{texte}") ? template : template + " {texte}"
        return t.replacingOccurrences(of: "{heure}", with: MomentFormat.string("HH:mm", date: date))
            .replacingOccurrences(of: "{date}", with: MomentFormat.string("YYYY-MM-DD", date: date))
            .replacingOccurrences(of: "{texte}", with: text)
    }

    /// Ajoute à la fin sans jamais écraser : un fichier présent mais illisible fait échouer l'écriture.
    static func append(_ line: String, to url: URL) throws {
        let fm = FileManager.default
        let placeholder = url.deletingLastPathComponent().appendingPathComponent(".\(url.lastPathComponent).icloud")
        if fm.fileExists(atPath: placeholder.path) {
            try? fm.startDownloadingUbiquitousItem(at: url)
            throw VaultError.downloading(url.lastPathComponent)
        }
        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)

        var coordination: NSError?
        var failure: Error?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], writingItemAt: url, options: .forMerging,
                                       error: &coordination) { readURL, writeURL in
            do {
                var content = ""
                if fm.fileExists(atPath: readURL.path) {
                    guard let old = String(data: try Data(contentsOf: readURL), encoding: .utf8) else {
                        throw VaultError.unreadable(url.lastPathComponent)
                    }
                    content = old.isEmpty || old.hasSuffix("\n") ? old : old + "\n"
                }
                try Data((content + line + "\n").utf8).write(to: writeURL, options: .atomic)
            } catch { failure = error }
        }
        if let error = failure ?? coordination { throw error }
    }
}
