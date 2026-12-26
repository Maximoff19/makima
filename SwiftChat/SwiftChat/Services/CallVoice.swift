import AVFoundation

/// Picks the voice Makima speaks with: a woman's Spanish voice, in the best quality installed.
/// iOS only lists enhanced and premium voices after the user downloads them in Settings.
struct CallVoice: Equatable {
    let id: String
    let name: String
    let language: String
    let quality: AVSpeechSynthesisVoiceQuality
    let isFemale: Bool

    /// True for the voice Makima is meant to have: a woman, enhanced or premium.
    var isIdeal: Bool { isFemale && quality != .default }

    /// Accents by preference; any other Spanish comes after them.
    private static let accents = ["es-AR", "es-MX", "es-US", "es-CO", "es-CL", "es-ES"]
    /// Synthetic voices report no gender, so the women are listed by name.
    private static let syntheticWomen = ["Sandy", "Shelley", "Flo", "Grandma"]

    static func best(in voices: [CallVoice]) -> CallVoice? {
        voices
            .filter { $0.language.hasPrefix("es") }
            .max { rank($0).lexicographicallyPrecedes(rank($1)) }
    }

    /// Compared left to right, higher wins: woman, quality, natural over synthetic, accent.
    private static func rank(_ voice: CallVoice) -> [Int] {
        let accent = accents.firstIndex(of: voice.language).map { accents.count - $0 } ?? 0
        let synthetic = syntheticWomen.firstIndex { voice.name.hasPrefix($0) }
        return [voice.isFemale ? 1 : 0, voice.quality.rawValue, synthetic == nil ? 1 : 0, accent, -(synthetic ?? 0)]
    }

    static func installed() -> CallVoice? {
        best(in: AVSpeechSynthesisVoice.speechVoices().map(CallVoice.init))
    }

    init(id: String, name: String, language: String, quality: AVSpeechSynthesisVoiceQuality, isFemale: Bool) {
        self.id = id
        self.name = name
        self.language = language
        self.quality = quality
        self.isFemale = isFemale
    }

    init(_ voice: AVSpeechSynthesisVoice) {
        let isSyntheticWoman = voice.gender == .unspecified && Self.syntheticWomen.contains { voice.name.hasPrefix($0) }
        self.init(
            id: voice.identifier, name: voice.name, language: voice.language, quality: voice.quality,
            isFemale: voice.gender == .female || isSyntheticWoman
        )
    }
}
