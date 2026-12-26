import AVFoundation
import Foundation
import OpenAI
import Speech

/// Speech-to-text. Runs on the iPhone with Apple's speech models, in Spanish and English at once,
/// and keeps the more confident result; falls back to Whisper on the private server when the
/// on-device models are unavailable.
enum TranscriptionService {
    static let displayName = "Apple, en el iPhone (español e inglés)"

    /// With `trustsSilence`, audio where the iPhone heard no words gives an empty text instead of
    /// asking the server, which may invent some. Calls need it: nobody reviews the text there.
    static func transcribe(wav: Data, trustsSilence: Bool = false) async throws -> String {
        do {
            return try await OnDevice.transcribe(wav: wav)
        } catch OnDevice.Failure.empty where trustsSilence {
            return ""
        } catch {
            try Task.checkCancellation()
        }
        return clean(try await transcribeOnServer(wav: wav))
    }

    private static func transcribeOnServer(wav: Data) async throws -> String {
        let language = SettingsManager.shared.transcriptionLanguage
        let query = AudioTranscriptionQuery(
            file: wav,
            fileType: .wav,
            model: Constants.Audio.transcriptionModel,
            language: language == "auto" ? nil : language,
            responseFormat: .json
        )
        return try await AppConfig.shared.makeClient().audioTranscriptions(query: query).text
    }

    /// Loads the on-device models by transcribing silence; the first real use is slow otherwise.
    static func warmUp() async {
        _ = try? await OnDevice.transcribe(wav: SilentPlayer.wav(seconds: 1))
    }

    /// Strips whitespace and wrapping quotes the server model sometimes adds.
    private static func clean(_ text: String) -> String {
        var result = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let quotes: [(Character, Character)] = [("\"", "\""), ("“", "”"), ("«", "»"), ("'", "'")]
        for (open, close) in quotes where result.count >= 2 && result.first == open && result.last == close {
            result = String(result.dropFirst().dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return result
    }
}

// MARK: - On device

private enum OnDevice {
    enum Failure: Error { case unavailable, empty }

    /// Spanish wins ties and near-ties: mixed sentences ("mandale el follow-up al lead") are
    /// Spanish with English words, which the Spanish model handles with the hints below.
    static let spanishBias = 0.08

    /// Words the Spanish model should expect: the assistant's name and common English software terms.
    static let hints = [
        "Makima", "Claude", "deploy", "backend", "frontend", "commit", "branch", "pull request", "bug",
        "server", "Docker", "Next.js", "TypeScript", "Python", "feedback", "dashboard", "email", "meeting",
    ]

    static func transcribe(wav: Data) async throws -> String {
        guard SpeechTranscriber.isAvailable else { throw Failure.unavailable }

        let url = FileManager.default.temporaryDirectory.appendingPathComponent("dictation-\(UUID().uuidString).wav")
        try wav.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }

        async let spanish = attempt(language: "es", hints: hints, url: url)
        async let english = attempt(language: "en", hints: ["Makima"], url: url)
        let candidates = await [spanish, english].compactMap { $0 }
        // No result at all means the models failed, not that nobody spoke.
        guard !candidates.isEmpty else { throw Failure.unavailable }

        guard let best = candidates.max(by: { score($0) < score($1) }), !best.text.isEmpty else {
            throw Failure.empty
        }
        return best.text
    }

    private struct Candidate {
        let language: String
        let text: String
        let confidence: Double
    }

    private static func score(_ candidate: Candidate) -> Double {
        candidate.confidence + (candidate.language == "es" ? spanishBias : 0)
    }

    private static func attempt(language: String, hints: [String], url: URL) async -> Candidate? {
        try? await run(language: language, hints: hints, url: url)
    }

    private static func run(language: String, hints: [String], url: URL) async throws -> Candidate {
        let preferred = Locale.current.language.languageCode?.identifier == language
            ? Locale.current
            : Locale(identifier: language == "es" ? "es-419" : "en-US")
        guard let locale = await SpeechTranscriber.supportedLocale(equivalentTo: preferred) else {
            throw Failure.unavailable
        }

        let transcriber = SpeechTranscriber(
            locale: locale,
            transcriptionOptions: [],
            reportingOptions: [],
            attributeOptions: [.transcriptionConfidence]
        )
        try await installAssets(for: transcriber, locale: locale)

        let context = AnalysisContext()
        context.contextualStrings[.general] = hints

        let file = try AVAudioFile(forReading: url)
        let collector = Task {
            var segments: [AttributedString] = []
            for try await result in transcriber.results { segments.append(result.text) }
            return segments
        }
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        try await analyzer.setContext(context)
        if let end = try await analyzer.analyzeSequence(from: file) {
            try await analyzer.finalizeAndFinish(through: end)
        } else {
            await analyzer.cancelAndFinishNow()
        }
        let segments = try await collector.value

        var text = ""
        var weighted = 0.0
        var characters = 0
        for segment in segments {
            text += String(segment.characters)
            for run in segment.runs {
                let count = segment[run.range].characters.count
                weighted += (run.transcriptionConfidence ?? 0) * Double(count)
                characters += count
            }
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return Candidate(language: language, text: trimmed, confidence: characters > 0 ? weighted / Double(characters) : 0)
    }

    /// Downloads the language model the first time; later runs find it installed.
    private static func installAssets(for transcriber: SpeechTranscriber, locale: Locale) async throws {
        let installed = await SpeechTranscriber.installedLocales
        if installed.contains(where: { $0.identifier(.bcp47) == locale.identifier(.bcp47) }) { return }
        _ = try? await AssetInventory.reserve(locale: locale)
        if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
            try await request.downloadAndInstall()
        }
    }
}
