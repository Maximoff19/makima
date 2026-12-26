import AVFoundation
import Combine

/// Speaks text aloud and reports which part of it is being said.
@MainActor
final class SpeechSpeaker: NSObject, ObservableObject {
    /// The whole text being spoken and how much of it (UTF-16 units) has been said.
    @Published private(set) var text = ""
    @Published private(set) var spokenLength = 0

    let voice = CallVoice.installed()
    /// False when only basic voices are left, which is when the call explains how to get a better one.
    var hasGoodVoice: Bool { voice?.isIdeal == true }

    private let synthesizer = AVSpeechSynthesizer()
    private var current: AVSpeechUtterance?
    /// What the voice reads: the text with its English words respelled.
    private var reading = SpokenText(original: "", spoken: "", changes: [])
    private var completion: CheckedContinuation<Void, Never>?

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    /// Returns when the text was said, or when `stop()` cuts it short.
    func speak(_ text: String) async {
        stop()
        guard !text.isEmpty, !Task.isCancelled else { return }
        let reading = EnglishWords.respelled(text)
        let utterance = AVSpeechUtterance(string: reading.spoken)
        utterance.voice = voice.flatMap { AVSpeechSynthesisVoice(identifier: $0.id) } ?? AVSpeechSynthesisVoice(language: "es-MX")
        self.reading = reading
        self.text = text
        spokenLength = 0
        current = utterance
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
        synthesizer.stopSpeaking(at: .immediate)
        finish()
    }

    private func finish() {
        current = nil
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
            if self.isCurrent(id) { self.spokenLength = self.reading.originalLength(forSpoken: end) }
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
