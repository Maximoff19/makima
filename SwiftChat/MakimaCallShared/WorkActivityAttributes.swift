import ActivityKit
import Foundation

/// Makima at work with the app closed, and the approvals she waits for. Shared by the app and its extension.
/// The server builds the same fields to open it by push (gateway/push.py), so keep the names in step.
nonisolated struct MakimaWorkAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        /// Empty while she just works.
        var approvalID = ""
        var title = "Makima está trabajando"
        var detail = "Te aviso cuando termine"
    }

    var name = "Makima"
}
