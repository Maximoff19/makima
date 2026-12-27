import Foundation

/// Makima's ElevenLabs voice. The private server holds the key and makes the request.
enum CloudVoice {
    struct Clip {
        let audio: Data
        /// When each word starts, and the length of the text (UTF-16 units) up to its end.
        let words: [(start: TimeInterval, end: Int)]
    }

    private struct Response: Decodable {
        let audio: Data
        /// One per Unicode scalar of the text, or empty when unknown.
        let starts: [TimeInterval]
    }

    static func clip(for text: String) async throws -> Clip {
        var request = URLRequest(url: URL(string: "https://\(AppConfig.shared.apiHost)/v1/audio/call-speech")!)
        request.httpMethod = "POST"
        request.timeoutInterval = 10
        request.setValue("Bearer \(AppConfig.shared.apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(["input": text])
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        let decoded = try JSONDecoder().decode(Response.self, from: data)
        return Clip(audio: decoded.audio, words: words(of: text, starts: decoded.starts))
    }

    private static func words(of text: String, starts: [TimeInterval]) -> [(start: TimeInterval, end: Int)] {
        guard starts.count == text.unicodeScalars.count else { return [] }
        var words: [(start: TimeInterval, end: Int)] = []
        var length = 0
        var isInWord = false
        for (scalar, start) in zip(text.unicodeScalars, starts) {
            length += scalar.utf16.count
            if scalar.properties.isWhitespace {
                isInWord = false
            } else if isInWord {
                words[words.count - 1].end = length
            } else {
                words.append((start, length))
                isInWord = true
            }
        }
        return words
    }

    /// Cuts a long text at sentence ends. The first piece is short, so the voice starts soon; the
    /// next ones load while it plays. Joined together they are the original text.
    static func pieces(of text: String) -> [String] {
        var pieces: [String] = []
        var piece = ""
        text.enumerateSubstrings(in: text.startIndex..., options: [.bySentences, .substringNotRequired]) { _, _, range, _ in
            piece += text[range]
            if piece.count >= (pieces.isEmpty ? 25 : 160) {
                pieces.append(piece)
                piece = ""
            }
        }
        if !piece.isEmpty { pieces.append(piece) }
        // The server takes up to 1000 characters; a "sentence" longer than that is rare.
        return pieces.flatMap { piece in
            stride(from: 0, to: piece.count, by: 900).map { String(piece.dropFirst($0).prefix(900)) }
        }
    }
}
