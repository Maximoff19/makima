import ActivityKit
import AppIntents

/// Where the notification's buttons end up. The app fills it in; the system runs these intents in its process.
@MainActor
enum ApprovalControls {
    static var decide: ((_ id: String, _ approved: Bool) async -> Void)?
}

nonisolated struct ApproveIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Aprobar"
    static let isDiscoverable = false
    /// With the iPhone locked, only its owner can say yes.
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Parameter(title: "Pedido") var id: String

    init() {}
    init(id: String) { self.id = id }

    @MainActor
    func perform() async throws -> some IntentResult {
        await ApprovalControls.decide?(id, true)
        return .result()
    }
}

nonisolated struct DeclineIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Declinar"
    static let isDiscoverable = false

    @Parameter(title: "Pedido") var id: String

    init() {}
    init(id: String) { self.id = id }

    @MainActor
    func perform() async throws -> some IntentResult {
        await ApprovalControls.decide?(id, false)
        return .result()
    }
}
