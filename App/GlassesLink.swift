import AVFoundation
import CoreMotion
import Foundation

/// Détection native des hochements de tête via CoreMotion (AirPods Pro/Max/3/4 et écouteurs compatibles)
/// ainsi que suivi de la sortie audio pour les écouteurs et lunettes connectées compatibles.
@MainActor
final class GlassesLink: NSObject, ObservableObject, CMHeadphoneMotionManagerDelegate {
    @Published private(set) var device = "Aucun accessoire détecté"
    @Published private(set) var session = "arrêtée"
    @Published private(set) var motion = "arrêté"
    @Published private(set) var isAvailable = false
    @Published private(set) var pitch = 0.0
    @Published private(set) var peak = 0.0
    @Published private(set) var samples = 0
    @Published private(set) var nods = 0
    @Published private(set) var log: [String] = []

    var detector = NodDetector()
    var onNod: () -> Void = {}

    private let manager = CMHeadphoneMotionManager()
    private var lastUI = Date.distantPast
    private var routeObserver: NSObjectProtocol?
    private(set) var configured = false
    private(set) var isRunning = false

    func configure() {
        guard !configured else { return }
        configured = true
        manager.delegate = self
        isAvailable = manager.isDeviceMotionAvailable
        routeObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.refreshDevice() }
        }
        refreshDevice()
        note(isAvailable
             ? "CoreMotion écouteurs disponible"
             : "Capteur de tête non disponible sur cet appareil (bouton iPhone et Siri prêts)")
    }

    func start() {
        configure()
        guard !isRunning else { return }
        isRunning = true
        refreshDevice()
        detector.reset()

        guard manager.isDeviceMotionAvailable else {
            session = "prêt (bouton / Siri)"
            motion = "non disponible"
            note("Démarrage sans capteur de tête : utilisez le bouton Dicter, le bouton Action ou Siri.")
            return
        }

        session = "active"
        motion = "actif"
        note("Écoute des hochements démarrée (CoreMotion)")

        manager.startDeviceMotionUpdates(to: .main) { [weak self] data, error in
            let timestamp = data?.timestamp
            let rx = data?.rotationRate.x
            let ry = data?.rotationRate.y
            let rz = data?.rotationRate.z
            let errMsg = error?.localizedDescription
            Task { @MainActor [weak self] in
                guard let self, self.isRunning else { return }
                if let errMsg {
                    self.motion = "erreur"
                    self.note("Capteur : \(errMsg)")
                    return
                }
                if let t = timestamp, let rx, let ry, let rz {
                    self.receive(t: t, pitchRate: rx, rollRate: ry, yawRate: rz)
                }
            }
        }
    }

    func stop() {
        isRunning = false
        if manager.isDeviceMotionActive {
            manager.stopDeviceMotionUpdates()
        }
        session = "arrêtée"
        motion = "arrêté"
        pitch = 0
        note("Écoute des hochements arrêtée")
    }

    func resetPeak() { peak = 0 }

    func refreshDevice() {
        let route = AVAudioSession.sharedInstance().currentRoute
        let external = route.outputs.first {
            $0.portType == .bluetoothA2DP || $0.portType == .bluetoothHFP || $0.portType == .bluetoothLE || $0.portType == .headphones
        } ?? route.inputs.first {
            $0.portType == .bluetoothHFP || $0.portType == .headsetMic
        }

        if let external {
            device = external.portName
        } else if manager.isDeviceMotionAvailable {
            device = "Écouteurs compatibles en attente"
        } else {
            device = "iPhone (bouton, Action ou Siri)"
        }
    }

    /// Sur AirPods (CMHeadphoneMotionManager), le tangage (hochement « oui ») est autour de X ;
    /// `NodDetector` attend le tangage sur son paramètre `y`.
    private func receive(t: Double, pitchRate: Double, rollRate: Double, yawRate: Double) {
        samples += 1
        if abs(pitchRate) > peak { peak = abs(pitchRate) }
        if Date().timeIntervalSince(lastUI) > 0.1 {
            pitch = pitchRate
            lastUI = Date()
        }
        if detector.feed(t: t, x: yawRate, y: pitchRate, z: rollRate) {
            nods += 1
            note("Hochement détecté")
            onNod()
        }
    }

    nonisolated func headphoneMotionManagerDidConnect(_ manager: CMHeadphoneMotionManager) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.isAvailable = true
            self.refreshDevice()
            self.note("Accessoire connecté : \(self.device)")
        }
    }

    nonisolated func headphoneMotionManagerDidDisconnect(_ manager: CMHeadphoneMotionManager) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.refreshDevice()
            self.note("Accessoire déconnecté")
        }
    }

    func note(_ text: String) {
        log.insert("\(Date().formatted(date: .omitted, time: .standard))  \(text)", at: 0)
        if log.count > 120 { log.removeLast() }
    }
}
