import Foundation

/// Reconnaît un hochement de tête dans le gyroscope des lunettes.
///
/// Axes des lunettes (mesurés par Meta dans son exemple BirdSpotter) : X vers le ciel,
/// Y latéral, Z vers l'avant. Hocher la tête = tourner autour de Y.
/// Un hochement = deux élans opposés et rapprochés sur Y, sans rotation dominante
/// sur X (« non » de la tête) ni Z (tête penchée).
struct NodDetector {
    /// Vitesse minimale d'un élan, en rad/s.
    var threshold = 1.1
    /// Nombre de hochements enchaînés exigés.
    var requiredNods = 1
    var refractory = 1.5

    private enum Phase { case idle, first(sign: Double, at: Double), second(startedAt: Double) }
    private var phase = Phase.idle
    private var nods: [Double] = []
    private var mutedUntil = -Double.infinity

    init(threshold: Double = 1.1, requiredNods: Int = 1) {
        self.threshold = threshold
        self.requiredNods = requiredNods
    }

    /// `t` en secondes, vitesses en rad/s. Renvoie `true` quand le geste est validé.
    mutating func feed(t: Double, x: Double, y: Double, z: Double) -> Bool {
        guard t >= mutedUntil else { return false }
        let pitchDominates = abs(y) > 1.4 * max(abs(x), abs(z))
        switch phase {
        case .idle:
            if abs(y) > threshold, pitchDominates { phase = .first(sign: y > 0 ? 1 : -1, at: t) }
        case let .first(sign, at):
            if t - at > 0.8 {
                phase = .idle
            } else if y * sign < -threshold * 0.8, pitchDominates {
                phase = .second(startedAt: at)
            }
        case let .second(startedAt):
            if t - startedAt > 1.4 {
                phase = .idle
            } else if abs(y) < threshold * 0.5 {
                phase = .idle
                nods = nods.filter { t - $0 < 1.8 } + [t]
                if nods.count >= requiredNods {
                    nods = []
                    mutedUntil = t + refractory
                    return true
                }
            }
        }
        return false
    }

    mutating func reset() {
        phase = .idle
        nods = []
        mutedUntil = -.infinity
    }
}
