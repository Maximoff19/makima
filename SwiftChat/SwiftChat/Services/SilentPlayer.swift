import AVFoundation

/// Plays silence for as long as a call lasts. iOS suspends an app in the background as soon as it
/// stops using audio, which would freeze the call while Makima thinks or the microphone is muted.
@MainActor
final class SilentPlayer {
    private var player: AVAudioPlayer?

    func start() {
        guard player == nil else { return }
        player = try? AVAudioPlayer(data: Self.wav(seconds: 1), fileTypeHint: AVFileType.wav.rawValue)
        player?.numberOfLoops = -1
        player?.play()
    }

    /// Audio route changes can pause it.
    func keepAlive() {
        if let player, !player.isPlaying { player.play() }
    }

    func stop() {
        player?.stop()
        player = nil
    }

    static func wav(seconds: Int) -> Data {
        AudioCaptureSink.wav(samples: Data(count: seconds * 16_000 * 2), sampleRate: 16_000)
    }
}
