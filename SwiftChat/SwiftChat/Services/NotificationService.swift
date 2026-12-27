import Foundation
import UIKit
import UserNotifications

extension Notification.Name {
    static let responseReminderOpened = Notification.Name("makima.response.reminder.opened")
}

/// Retained by the app; tapping a notification brings its chat into view.
final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationDelegate()

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse) async {
        guard let chatID = response.notification.request.content.userInfo["response_chat_id"] as? String else { return }
        await MainActor.run {
            UserDefaults.standard.set(chatID, forKey: "makima.openResponseChatID")
            NotificationCenter.default.post(name: .responseReminderOpened, object: nil)
        }
    }
}

/// The notification with Makima's answer, for when it finishes while the app is not on screen.
enum NotificationService {
    /// Ask once at launch. iOS only shows the prompt on the first request, so
    /// calling it repeatedly is harmless and keeps the flow simple.
    @MainActor
    static func requestAuthorization() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
            guard granted else { return }
            registerCategories()
        }
    }

    /// Earlier versions scheduled calendar and to-do reminders; nothing in the app manages them now.
    static func removeLegacyAgendaReminders() {
        Task {
            let center = UNUserNotificationCenter.current()
            let old = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix("makima.agenda.") }
            center.removePendingNotificationRequests(withIdentifiers: old)
        }
    }

    private static func registerCategories() {
        // No actions are registered; the category only makes the intent explicit
        // so a future "open chat" action has somewhere to live.
        let open = UNNotificationAction(identifier: "makima.open", title: "Abrir chat", options: .foreground)
        let category = UNNotificationCategory(
            identifier: "makima.response",
            actions: [open],
            intentIdentifiers: []
        )
        UNUserNotificationCenter.current().setNotificationCategories([category])
    }

    /// What the answer says, without Markdown. iOS shows the start and the rest on a long press.
    static func content(for result: FinishedResponse) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        if result.status == "completed" {
            let spoken = CallSpeech.speakable(result.text)
            content.title = "Makima"
            content.body = spoken.isEmpty ? "Tu respuesta está lista." : String(spoken.prefix(1000))
        } else {
            content.title = "Makima no pudo terminar"
            content.body = result.error ?? "Abre el chat para intentarlo de nuevo."
        }
        content.sound = .default
        content.categoryIdentifier = "makima.response"
        if let chatID = result.chatID { content.userInfo = ["response_chat_id": chatID] }
        return content
    }

    @MainActor
    static func notifyFinished(_ result: FinishedResponse) {
        guard UIApplication.shared.applicationState != .active else { return }
        UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: result.id, content: content(for: result), trigger: nil))
    }

    /// Once the app is open its answers are in the chats. Also drops the timed reminders of earlier versions.
    static func clearAll() {
        let center = UNUserNotificationCenter.current()
        center.removeAllDeliveredNotifications()
        center.removeAllPendingNotificationRequests()
    }
}
