import Foundation

enum Destination: String, Codable, CaseIterable, Identifiable {
    case obsidian, reminder, file, clipboard, whatsapp, sms, mail, share
    var id: String { rawValue }

    var title: String {
        switch self {
        case .obsidian: "Obsidian"
        case .reminder: "Rappels"
        case .file: "Fichier de l'app"
        case .clipboard: "Presse-papiers"
        case .whatsapp: "WhatsApp"
        case .sms: "SMS"
        case .mail: "Mail"
        case .share: "Partager…"
        }
    }
    var icon: String {
        switch self {
        case .obsidian: "book.closed"
        case .reminder: "checklist"
        case .file: "doc.text"
        case .clipboard: "doc.on.clipboard"
        case .whatsapp: "phone.bubble"
        case .sms: "message"
        case .mail: "envelope"
        case .share: "square.and.arrow.up"
        }
    }
    /// Ces destinations ouvrent une autre app ou une feuille : impossible écran verrouillé.
    var needsScreen: Bool { [.whatsapp, .sms, .mail, .share].contains(self) }
}

/// Destination dictée en début de phrase (FR & EN) : « rappel acheter du pain », « remind me to call Alex », « WhatsApp j'arrive »…
enum VoiceRouter {
    private static let rules: [(String, Destination)] = [
        (#"^(?:rappel(?:le[- ]moi)?(?:\s+(?:de|d['’]))?|remind(?:er|\s+me(?:\s+to)?))"#, .reminder),
        (#"^obsidian"#, .obsidian),
        (#"^what'?s\s?app"#, .whatsapp),
        (#"^(?:sms|texto|text(?:\s+message)?)"#, .sms),
        (#"^(?:par (?:e-?)?mail|e-?mail|mail)"#, .mail),
    ]

    static func parse(_ text: String) -> (destination: Destination?, body: String) {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        for (pattern, destination) in rules {
            // Le mot-clé doit être un mot entier, suivi d'un vrai contenu.
            let full = pattern + #"(?:(?<=['’])|[\s,:.]+)(?=\S)"#
            guard let r = clean.range(of: full, options: [.regularExpression, .caseInsensitive]) else { continue }
            let body = String(clean[r.upperBound...])
            return (destination, body.prefix(1).uppercased() + body.dropFirst())
        }
        return (nil, clean)
    }
}

/// Traduit les formats de date d'Obsidian (syntaxe Moment.js) : « YYYY/MM/YYYY-MM-DD », « [Jour] D »…
enum MomentFormat {
    static func string(_ format: String, date: Date, locale: Locale = Locale(identifier: "fr_FR"),
                       timeZone: TimeZone = .current) -> String {
        let tokens: [(String, String)] = [
            ("YYYY", "yyyy"), ("GGGG", "YYYY"), ("gggg", "YYYY"), ("YY", "yy"), ("MMMM", "MMMM"), ("MMM", "MMM"),
            ("MM", "MM"), ("M", "M"), ("DDDD", "DDD"), ("DD", "dd"), ("D", "d"), ("dddd", "EEEE"),
            ("ddd", "EEE"), ("WW", "ww"), ("W", "w"), ("ww", "ww"), ("w", "w"), ("HH", "HH"), ("H", "H"), ("mm", "mm"),
        ]
        let f = DateFormatter()
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = timeZone
        f.calendar = calendar
        f.locale = locale
        f.timeZone = timeZone
        var out = "", rest = Substring(format)
        while let c = rest.first {
            if c == "[", let end = rest.firstIndex(of: "]") {
                out += rest[rest.index(after: rest.startIndex)..<end]
                rest = rest[rest.index(after: end)...]
            } else if let (moment, apple) = tokens.first(where: { rest.hasPrefix($0.0) }) {
                f.dateFormat = apple
                out += f.string(from: date)
                rest = rest.dropFirst(moment.count)
            } else {
                out.append(c)
                rest = rest.dropFirst()
            }
        }
        return out
    }
}
