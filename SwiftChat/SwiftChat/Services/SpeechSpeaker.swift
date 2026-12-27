import AVFoundation
import Combine

/// Speaks text aloud and reports which part of it is being said. Uses Makima's ElevenLabs voice
/// and falls back to the iPhone's when the server or the credits fail.
@MainActor
final class SpeechSpeaker: NSObject, ObservableObject {
    /// The whole text being spoken and how much of it (UTF-16 units) has been said.
    @Published private(set) var text = ""
    @Published private(set) var spokenLength = 0

    /// True while sound comes out, not while the voice is still loading.
    @Published private(set) var isAudible = false

    let voice = CallVoice.installed()
    /// False when only basic voices are left, which is when the call explains how to get a better one.
    var hasGoodVoice: Bool { usesCloud || voice?.isIdeal == true }

    /// After a failure the cloud voice rests, so each phrase does not wait for it in vain.
    private static let cloudRest: TimeInterval = 60
    @Published private var cloudFailure: Date?
    private var usesCloud: Bool { cloudFailure.map { Date.now.timeIntervalSince($0) > Self.cloudRest } ?? true }
    private var player: AVAudioPlayer?
    private var loading: Task<CloudVoice.Clip?, Never>?
    /// Changes with every text and every stop, so an older one knows it is over.
    private var turn = 0

    private let synthesizer = AVSpeechSynthesizer()
    private var current: AVSpeechUtterance?
    /// What the voice reads: the text with its English words respelled.
    private var reading = SpokenText(original: "", spoken: "", changes: [])
    /// Where that part starts in the whole text.
    private var offset = 0
    private var completion: CheckedContinuation<Void, Never>?

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    /// Returns when the text was said, or when `stop()` cuts it short.
    func speak(_ text: String) async {
        stop()
        guard !text.isEmpty, !Task.isCancelled else { return }
        self.text = text
        spokenLength = 0
        let said = await withTaskCancellationHandler {
            usesCloud ? await speakFromCloud(text) : 0
        } onCancel: {
            Task { @MainActor in self.stop() }
        }
        guard let said, !Task.isCancelled else { return }
        let rest = (text as NSString).substring(from: said)
        if !rest.isEmpty { await speakOnDevice(rest, offset: said) }
    }

    /// Returns how much was said (UTF-16 units) before the voice failed, or nil if it was stopped.
    private func speakFromCloud(_ text: String) async -> Int? {
        let turn = turn
        let pieces = CloudVoice.pieces(of: text)
        var said = 0
        for (index, piece) in pieces.enumerated() {
            if index == 0 { load(piece) }
            let clip = await loading?.value
            guard self.turn == turn, !Task.isCancelled else { return nil }
            guard let clip, let player = try? AVAudioPlayer(data: clip.audio), player.play() else {
                cloudFailure = .now
                loading?.cancel()
                return said
            }
            cloudFailure = nil
            self.player = player
            isAudible = true
            if index + 1 < pieces.count { load(pieces[index + 1]) }
            let length = piece.utf16.count
            while self.turn == turn, !Task.isCancelled, player.isPlaying {
                let heard = if clip.words.isEmpty {
                    Int(Double(length) * player.currentTime / max(player.duration, 0.1))
                } else {
                    clip.words.last { $0.start <= player.currentTime }?.end ?? 0
                }
                if spokenLength != said + heard { spokenLength = said + heard }
                try? await Task.sleep(for: .milliseconds(40))
            }
            guard self.turn == turn, !Task.isCancelled else { return nil }
            isAudible = false
            said += length
            spokenLength = said
        }
        return said
    }

    private func load(_ piece: String) {
        loading = Task { try? await CloudVoice.clip(for: piece) }
    }

    private func speakOnDevice(_ text: String, offset: Int) async {
        let reading = EnglishWords.respelled(text)
        let utterance = AVSpeechUtterance(string: reading.spoken)
        utterance.voice = voice.flatMap { AVSpeechSynthesisVoice(identifier: $0.id) } ?? AVSpeechSynthesisVoice(language: "es-MX")
        self.reading = reading
        self.offset = offset
        current = utterance
        isAudible = true
        await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                completion = continuation
                synthesizer.speak(utterance)
            }
        } onCancel: {
            Task { @MainActor in self.stop() }
        }
    }

    func stop() {
        turn += 1
        loading?.cancel()
        loading = nil
        player?.stop()
        player = nil
        synthesizer.stopSpeaking(at: .immediate)
        finish()
    }

    private func finish() {
        current = nil
        isAudible = false
        completion?.resume()
        completion = nil
    }

    private func isCurrent(_ id: ObjectIdentifier) -> Bool {
        current.map(ObjectIdentifier.init) == id
    }
}

extension SpeechSpeaker: AVSpeechSynthesizerDelegate {
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, willSpeakRangeOfSpeechString characterRange: NSRange, utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        let end = characterRange.location + characterRange.length
        Task { @MainActor in
            if self.isCurrent(id) { self.spokenLength = self.offset + self.reading.originalLength(forSpoken: end) }
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in
            if self.isCurrent(id) { self.finish() }
        }
    }

    // Also covers speech the system cuts short; a call must never wait forever.
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in
            if self.isCurrent(id) { self.finish() }
        }
    }
}
