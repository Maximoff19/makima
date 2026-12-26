import Foundation

/// Text and timing rules of a voice call, free of audio and UI.
enum CallSpeech {
    /// Turns a chat answer into something that can be read aloud: no code, charts, tables or Markdown.
    static func speakable(_ markdown: String) -> String {
        var text = markdown
        func replace(_ pattern: String, _ template: String) {
            text = text.replacingOccurrences(of: pattern, with: template, options: .regularExpression)
        }
        replace("(?s)```.*?(```|$)", "\n")
        replace("(?m)^\\s*\\|.*$", "")
        replace("!\\[[^\\]]*\\]\\([^)]*\\)", "")
        replace("\\[([^\\]]+)\\]\\([^)]*\\)", "$1")
        replace("https?://\\S+", "")
        replace("(?m)^\\s*(#{1,6}|>|[-*+•])\\s+", "")
        replace("(?m)^\\s*([-*_]\\s*){3,}$", "")
        replace("[*`~]", "")
        replace("(?<![\\p{L}\\p{N}])_+|_+(?![\\p{L}\\p{N}])", "")
        // Lines are separate ideas: end each with a stop so the voice pauses.
        return text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .map { ".:;,!?…".contains($0.last!) ? $0 : $0 + "." }
            .joined(separator: " ")
    }

    /// The sentence being said, split into the part already heard and the part to come.
    static func caption(of text: String, spokenLength: Int) -> (spoken: String, upcoming: String) {
        let length = (text as NSString).length
        guard length > 0 else { return ("", "") }
        let cut = min(max(spokenLength, 0), length)
        var sentence = NSRange(location: 0, length: length)
        text.enumerateSubstrings(in: text.startIndex..., options: [.bySentences, .substringNotRequired]) { _, range, _, stop in
            sentence = NSRange(range, in: text)
            if cut <= sentence.location + sentence.length { stop = true }
        }
        let source = text as NSString
        let heard = max(cut - sentence.location, 0)
        return (
            source.substring(with: NSRange(location: sentence.location, length: heard)),
            source.substring(with: NSRange(location: sentence.location + heard, length: sentence.length - heard))
        )
    }
}

/// Decides from microphone levels (0...1) when the user finished talking.
struct EndOfSpeechDetector {
    enum State { case waiting, talking, finished }

    static let pause: TimeInterval = 1
    static let minimumSpeech: TimeInterval = 0.2
    static let longestTurn: TimeInterval = 60

    private(set) var state = State.waiting
    private var noise: Double?
    private var speech: TimeInterval = 0
    private var silence: TimeInterval = 0
    private var turn: TimeInterval = 0

    mutating func feed(level: Double, duration: TimeInterval) {
        guard state != .finished else { return }
        // The floor drops at once to quieter sounds and climbs slowly, so a steady hum
        // becomes background while the dips between words keep it below the voice.
        let floor = min((noise ?? level) + 0.04 * duration, level)
        noise = floor
        let isVoice = level > max(0.22, floor + 0.15)

        if isVoice {
            speech += duration
            silence = 0
            if speech >= Self.minimumSpeech { state = .talking }
        } else {
            silence += duration
            if state == .waiting, silence > 0.4 { speech = 0 }
        }
        guard state == .talking else { return }
        turn += duration
        if silence >= Self.pause || turn >= Self.longestTurn { state = .finished }
    }
}
