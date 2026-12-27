import ActivityKit
import Foundation

/// The Live Activity shown on the lock screen during a call. Shared by the app and its extension.
nonisolated struct CallActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var status: CallStatus
        var isMuted: Bool
    }

    let startedAt: Date
}

nonisolated enum CallStatus: String, Codable {
    case connecting, listening, thinking, speaking

    /// Muting only matters on the user's turn: Makima still thinks and speaks with the mic off.
    func label(isMuted: Bool) -> String {
        switch self {
        case .connecting: "Llamando…"
        case .listening: isMuted ? "Micrófono silenciado" : "Escuchando"
        case .thinking: "Pensando"
        case .speaking: "Hablando"
        }
    }
}
