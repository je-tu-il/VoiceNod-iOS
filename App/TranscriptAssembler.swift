import Foundation

/// Recolle les morceaux de la reconnaissance vocale d'Apple.
///
/// Après une pause, iOS peut repartir d'un texte vide : sans recollage, tout ce qui
/// précède la pause serait perdu.
struct TranscriptAssembler {
    private var committed = ""
    private(set) var text = ""

    mutating func update(_ piece: String, segmentEnded: Bool, isFinal: Bool) {
        let piece = piece.trimmingCharacters(in: .whitespacesAndNewlines)
        if !piece.isEmpty {
            if committed.isEmpty || Self.key(piece).hasPrefix(Self.key(committed)) {
                text = piece                       // iOS renvoie tout depuis le début
            } else if isFinal, Self.key(committed).hasSuffix(Self.key(piece)) {
                text = committed                   // iOS répète le dernier segment
            } else {
                text = committed + " " + piece     // iOS est reparti de zéro
            }
        }
        if segmentEnded || isFinal { committed = text }
    }

    /// À appeler quand une nouvelle requête de reconnaissance prend le relais.
    mutating func seal() { committed = text }

    private static func key(_ s: String) -> String {
        s.lowercased().filter { $0.isLetter || $0.isNumber }
    }
}
