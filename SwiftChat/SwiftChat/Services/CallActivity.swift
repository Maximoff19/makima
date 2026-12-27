import ActivityKit
import UIKit

/// Keeps the call's Live Activity in step with the call. Without permission for Live
/// Activities every step does nothing and the call works as always.
@MainActor
final class CallActivity {
    private var activity: Activity<CallActivityAttributes>?
    /// Updates run one after another, or a late one could overwrite a newer state.
    private var queue: Task<Void, Never>?
    private var terminationObserver: NSObjectProtocol?

    /// What to show for a phase; nil once the call broke and there is nothing left to control.
    static func state(for phase: VoiceCallModel.Phase, isMuted: Bool) -> CallActivityAttributes.ContentState? {
        let status: CallStatus
        switch phase {
        case .connecting: status = .connecting
        case .listening: status = .listening
        case .thinking: status = .thinking
        case .speaking: status = .speaking
        case .failed: return nil
        }
        return .init(status: status, isMuted: isMuted)
    }

    func start() {
        guard activity == nil, ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        activity = try? Activity.request(
            attributes: CallActivityAttributes(startedAt: .now),
            content: ActivityContent(state: .init(status: .connecting, isMuted: false), staleDate: nil)
        )
        guard activity != nil else { return }
        terminationObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.willTerminateNotification, object: nil, queue: nil
        ) { _ in Self.endBeforeTermination() }
    }

    /// nil ends it.
    func show(_ state: CallActivityAttributes.ContentState?) {
        guard let state else { return end() }
        guard let activity else { return }
        enqueue { await activity.update(ActivityContent(state: state, staleDate: nil)) }
    }

    func end() {
        guard let activity else { return }
        self.activity = nil
        if let terminationObserver { NotificationCenter.default.removeObserver(terminationObserver) }
        terminationObserver = nil
        enqueue { await activity.end(nil, dismissalPolicy: .immediate) }
    }

    private func enqueue(_ work: @escaping () async -> Void) {
        queue = Task { [queue] in
            await queue?.value
            await work()
        }
    }

    /// The process is about to die, so this has to wait for the system to take the activity off.
    private nonisolated static func endBeforeTermination() {
        let done = DispatchSemaphore(value: 0)
        Task.detached {
            for activity in Activity<CallActivityAttributes>.activities {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
            done.signal()
        }
        _ = done.wait(timeout: .now() + 1)
    }
}
