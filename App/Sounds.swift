import AVFoundation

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

/// Bips courts et confirmations vocales au premier plan, routés vers la sortie audio active.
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

    func say(_ text: String, locale: String = "fr-FR") {
        let u = AVSpeechUtterance(string: text)
        u.voice = AVSpeechSynthesisVoice(language: locale) ?? AVSpeechSynthesisVoice(language: "fr-FR")
        synth.speak(u)
    }

    func hush() { synth.stopSpeaking(at: .immediate) }

    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish u: AVSpeechUtterance) {
        Task { @MainActor in if !self.synth.isSpeaking { self.onIdle() } }
    }
}
