import Foundation

/// Wire format for the gateway's optional lighter model.
///
/// The gateway (`gateway/app.py`) maps the `makima-fast` request id onto the
/// `MAKIMA_FAST_MODEL` environment variable. That variable is empty by default,
/// so with no lighter model pulled the gateway answers HTTP 400 — the toggle in
/// Settings is therefore off by default.
enum FastModel {
    /// The id the iOS client sends. Must match `FAST_MODEL_ID` in gateway/app.py.
    static let requestId = "makima-fast"
}

enum SuperModel {
    static let requestId = "makima-super"
}

/// Response modes offered by the picker at the top of the chat.
enum FastModelChoice: Hashable, CaseIterable {
    /// The main model (`MAKIMA_MODEL`). Default.
    case standard
    /// The text-only model (`MAKIMA_FAST_MODEL`), Claude Haiku by default.
    case lightweight
    case superMode

    static let allCases: [FastModelChoice] = [.lightweight, .standard, .superMode]

    var name: String {
        switch self {
        case .lightweight: "Makima Fast"
        case .standard: "Makima"
        case .superMode: "Makima Super"
        }
    }

    var detail: String {
        switch self {
        case .lightweight: "Haiku · la más rápida"
        case .standard: "Sonnet · equilibrada"
        case .superMode: "Opus · para lo más difícil"
        }
    }

    var icon: String {
        switch self {
        case .lightweight: "hare"
        case .standard: "sparkle"
        case .superMode: "bolt"
        }
    }
}

extension SettingsManager {
    /// The two stored switches seen as one choice.
    var responseMode: FastModelChoice {
        get { superModeEnabled ? .superMode : lightweightModelMode ? .lightweight : .standard }
        set {
            superModeEnabled = newValue == .superMode
            lightweightModelMode = newValue == .lightweight
        }
    }
}
