import AVFoundation
import MediaPlayer

enum Tone {
    /// Petit WAV mono 16 bits ; `frequency` 0 = silence.
    static func wav(_ notes: [(frequency: Double, seconds: Double)], volume: Double = 0.35) -> Data {
        let rate = 22_050.0
        var pcm = Data()
        for note in notes {
            let n = Int(rate * note.seconds)
            for i in 0..<n {
                let envelope = min(1, Double(min(i, n - i)) / 200)
                let v = note.frequency == 0 ? 0 : sin(2 * .pi * note.frequency * Double(i) / rate) * volume * envelope
                withUnsafeBytes(of: Int16(v * 32_767).littleEndian) { pcm.append(contentsOf: $0) }
            }
        }
        var d = Data()
        func u32(_ v: Int) { withUnsafeBytes(of: UInt32(v).littleEndian) { d.append(contentsOf: $0) } }
        func u16(_ v: Int) { withUnsafeBytes(of: UInt16(v).littleEndian) { d.append(contentsOf: $0) } }
        d.append(Data("RIFF".utf8)); u32(36 + pcm.count); d.append(Data("WAVEfmt ".utf8))
        u32(16); u16(1); u16(1); u32(Int(rate)); u32(Int(rate) * 2); u16(2); u16(16)
        d.append(Data("data".utf8)); u32(pcm.count); d.append(pcm)
        return d
    }
}

/// Bips et voix, dans les lunettes quand elles sont la sortie audio.
@MainActor
final class Speaker: NSObject, AVSpeechSynthesizerDelegate {
    private let synth = AVSpeechSynthesizer()
    private var player: AVAudioPlayer?
    var onIdle: () -> Void = {}

    override init() {
        super.init()
        synth.delegate = self
        synth.usesApplicationAudioSession = true
    }

    var isSpeaking: Bool { synth.isSpeaking }

    func beepStart() { play([(880, 0.12)]) }
    func beepStop() { play([(660, 0.09), (0, 0.04), (440, 0.12)]) }
    func beepError() { play([(220, 0.3)]) }

    private func play(_ notes: [(frequency: Double, seconds: Double)]) {
        player = try? AVAudioPlayer(data: Tone.wav(notes))
        player?.play()
    }

    func say(_ text: String) {
        let u = AVSpeechUtterance(string: text)
        u.voice = AVSpeechSynthesisVoice(language: "fr-FR")
        synth.speak(u)
    }
    func hush() { synth.stopSpeaking(at: .immediate) }

    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish u: AVSpeechUtterance) {
        Task { @MainActor in if !self.synth.isSpeaking { self.onIdle() } }
    }
}

/// Secours sans SDK Meta : un tap sur la branche envoie « lecture/pause » en Bluetooth.
/// On joue du silence pour que cette commande nous revienne.
@MainActor
final class TapCatcher {
    var onTap: () -> Void = {}
    private var player: AVAudioPlayer?
    private var targets: [(MPRemoteCommand, Any)] = []

    func start() {
        stop()
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback)
        try? session.setActive(true)
        player = try? AVAudioPlayer(data: Tone.wav([(0, 2)]))
        player?.numberOfLoops = -1
        player?.play()
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: "VoiceNod prêt", MPMediaItemPropertyArtist: "Tap sur la branche pour dicter",
            MPNowPlayingInfoPropertyPlaybackRate: 1.0,
        ]
        let c = MPRemoteCommandCenter.shared()
        for command in [c.playCommand, c.pauseCommand, c.togglePlayPauseCommand] {
            let target = command.addTarget { [weak self] _ in
                Task { @MainActor in self?.onTap() }
                return .success
            }
            targets.append((command, target))
        }
    }

    func stop() {
        targets.forEach { $0.0.removeTarget($0.1) }
        targets = []
        player?.stop()
        player = nil
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }
}
