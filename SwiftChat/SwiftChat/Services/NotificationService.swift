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
        // With the app open the answer and the approval card are already on screen.
        ["makima.response", "makima.approval"].contains(notification.request.content.categoryIdentifier)
            && notification.request.trigger is UNPushNotificationTrigger ? [] : [.banner, .sound]
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse) async {
        let info = response.notification.request.content.userInfo
        if let id = info["notice_id"] as? String,
           ["makima.approve", "makima.decline"].contains(response.actionIdentifier) {
            await Inbox.shared.decide(id, approved: response.actionIdentifier == "makima.approve")
            return
        }
        guard let chatID = info["response_chat_id"] as? String, !chatID.isEmpty else { return }
        let wantsFix = response.actionIdentifier == "makima.fix"
        await MainActor.run {
            if wantsFix { UserDefaults.standard.set(chatID, forKey: "makima.fixChatID") }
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
        let open = UNNotificationAction(identifier: "makima.open", title: "Abrir chat", options: .foreground)
        let category = UNNotificationCategory(
            identifier: "makima.response",
            actions: [open],
            intentIdentifiers: []
        )
        let decline = UNNotificationAction(identifier: "makima.decline", title: "Declinar", options: [])
        let approve = UNNotificationAction(identifier: "makima.approve", title: "Aprobar", options: .authenticationRequired)
        let fix = UNNotificationAction(identifier: "makima.fix", title: "Arreglar", options: .foreground)
        UNUserNotificationCenter.current().setNotificationCategories([
            category,
            UNNotificationCategory(identifier: "makima.approval", actions: [approve, decline], intentIdentifiers: []),
            UNNotificationCategory(identifier: "makima.alert", actions: [fix, open], intentIdentifiers: []),
        ])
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

    /// An alert, a scheduled task's result, or an approval that could not open its Live Activity.
    static func notify(_ notice: Notice) {
        let content = UNMutableNotificationContent()
        content.title = notice.title
        content.body = String(notice.body.prefix(1000))
        content.sound = .default
        content.categoryIdentifier = ["approval": "makima.approval", "alert": "makima.alert"][notice.kind] ?? "makima.response"
        content.userInfo = ["notice_id": notice.id, "response_chat_id": notice.chat?.id ?? ""]
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: notice.id, content: content, trigger: nil))
    }

    /// Once the app is open its answers are in the chats. Also drops the timed reminders of earlier versions.
    static func clearAll() {
        let center = UNUserNotificationCenter.current()
        center.removeAllDeliveredNotifications()
        center.removeAllPendingNotificationRequests()
    }
}
