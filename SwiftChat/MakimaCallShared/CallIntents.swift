import ActivityKit
import AppIntents

/// The running call, as seen by the Live Activity's buttons. The app fills it in; in the
/// extension it stays empty because the system runs these intents in the app's process.
@MainActor
enum CallControls {
    static var toggleMute: (() -> Void)?
    static var hangUp: (() -> Void)?

    /// Takes the activities off the screen, for example one left by a call that crashed.
    static func endActivities() async {
        for activity in Activity<CallActivityAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }
}

/// `AudioRecordingIntent` lets iOS turn the microphone back on with the app in the background.
nonisolated struct ToggleCallMuteIntent: LiveActivityIntent, AudioRecordingIntent {
    static let title: LocalizedStringResource = "Silenciar o activar el micrófono"
    static let isDiscoverable = false

    @MainActor
    func perform() async throws -> some IntentResult {
        if let toggleMute = CallControls.toggleMute { toggleMute() } else { await CallControls.endActivities() }
        return .result()
    }
}

nonisolated struct HangUpCallIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Colgar"
    static let isDiscoverable = false

    @MainActor
    func perform() async throws -> some IntentResult {
        CallControls.hangUp?()
        await CallControls.endActivities()
        return .result()
    }
}
