import Foundation
import UIKit

extension Notification.Name {
    static let responseFinished = Notification.Name("makima.response.finished")
}

/// A turn that is over, as the server stored it. `raw` includes the progress blocks.
struct FinishedResponse: Codable {
    let id: String
    let chatID: String?
    let status: String
    let error: String?
    let raw: String?
    /// The server already sent this one as an Apple notification.
    var push: Bool?

    enum CodingKeys: String, CodingKey {
        case id, status, error, raw, push
        case chatID = "chat_id"
    }

    var text: String {
        var tail = ""
        return ChecklistProtocol.split(raw ?? "", pending: &tail).text
    }
}

/// Learns that an answer finished while the app is suspended or closed by iOS.
///
/// Each turn opens a background download that the server completes when the answer is ready.
/// iOS keeps that download outside the app and wakes the app when it ends, so the notification
/// carries the real answer and the chat already shows it when it is opened.
/// Swiping the app away in the app switcher cancels background downloads; that is an iOS rule.
@MainActor
final class ResponseWatcher: NSObject {
    static let shared = ResponseWatcher()

    /// During a call the answer is spoken, so it needs no notification.
    var isMuted = false
    /// Given by iOS when it wakes the app; called once every finished download was handled.
    var onEventsHandled: (() -> Void)?

    private lazy var session: URLSession = {
        let configuration = URLSessionConfiguration.background(withIdentifier: "com.3s.Makima.responses")
        configuration.isDiscretionary = false
        configuration.sessionSendsLaunchEvents = true
        configuration.timeoutIntervalForRequest = 120  // The server sends a byte every 10 seconds.
        configuration.timeoutIntervalForResource = 7 * 86_400  // The inbox may wait for days.
        return URLSession(configuration: configuration, delegate: self, delegateQueue: .main)
    }()

    /// Takes back the downloads that iOS kept going.
    func reconnect() { _ = session }

    /// Call it while the app is on screen: iOS may delay downloads that start in the background.
    func watch(_ pending: PendingResponse) {
        guard Self.result(for: pending.turnID) == nil,
              let url = URL(string: "https://\(pending.host)/v1/responses/\(pending.turnID)?wait=true") else { return }
        download(url, name: pending.turnID)
    }

    private static let inboxName = "inbox"
    private var inboxAdvanced = false

    /// Waits for what Makima sends on her own: approvals, alerts and scheduled tasks.
    func watchInbox() {
        guard !AppConfig.shared.apiHost.isEmpty, !AppConfig.shared.apiKey.isEmpty, let url = Inbox.url else { return }
        download(url, name: Self.inboxName)
    }

    private func download(_ url: URL, name: String) {
        var request = URLRequest(url: url)
        request.setValue("Bearer \(AppConfig.shared.apiKey)", forHTTPHeaderField: "Authorization")
        session.getAllTasks { [session] tasks in
            guard !tasks.contains(where: { $0.taskDescription == name && $0.state == .running }) else { return }
            let task = session.downloadTask(with: request)
            task.taskDescription = name
            task.resume()
        }
    }

    /// The answer was already shown or is no longer wanted.
    func stop(turnID: String) {
        Self.forget(turnID)
        session.getAllTasks { tasks in
            tasks.filter { $0.taskDescription == turnID }.forEach { $0.cancel() }
        }
    }

    // MARK: - Stored results

    private static func fileURL(_ turnID: String) -> URL {
        URL.cachesDirectory.appending(path: "response-\(turnID).json")
    }

    static func result(for turnID: String) -> FinishedResponse? {
        guard let data = try? Data(contentsOf: fileURL(turnID)) else { return nil }
        return try? JSONDecoder().decode(FinishedResponse.self, from: data)
    }

    static func forget(_ turnID: String) {
        try? FileManager.default.removeItem(at: fileURL(turnID))
    }

    private func finished(turnID: String, data: Data) {
        guard let result = try? JSONDecoder().decode(FinishedResponse.self, from: data), result.id == turnID,
              ["completed", "failed", "interrupted"].contains(result.status) else { return }
        // On disk first: iOS may have started the app without its window.
        try? data.write(to: Self.fileURL(turnID), options: .atomic)
        NotificationCenter.default.post(name: .responseFinished, object: turnID)
        Inbox.shared.endWork()
        if !isMuted, result.push != true { NotificationService.notifyFinished(result) }
    }
}

extension ResponseWatcher: URLSessionDownloadDelegate {
    // The session calls its delegate on the main queue.
    nonisolated func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                                didFinishDownloadingTo location: URL) {
        guard (downloadTask.response as? HTTPURLResponse)?.statusCode == 200,
              let turnID = downloadTask.taskDescription,
              let data = try? Data(contentsOf: location) else { return }
        MainActor.assumeIsolated {
            if turnID == Self.inboxName { inboxAdvanced = Inbox.shared.receive(data) } else { finished(turnID: turnID, data: data) }
        }
    }

    nonisolated func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        guard task.taskDescription == "inbox" else { return }
        MainActor.assumeIsolated {
            // Only after real news, or an error answer would repeat forever. Opening the app always retries.
            if inboxAdvanced { watchInbox() }
            inboxAdvanced = false
        }
    }

    nonisolated func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        MainActor.assumeIsolated {
            onEventsHandled?()
            onEventsHandled = nil
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, handleEventsForBackgroundURLSession identifier: String,
                     completionHandler: @escaping () -> Void) {
        ResponseWatcher.shared.onEventsHandled = completionHandler
        ResponseWatcher.shared.reconnect()
    }

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        application.registerForRemoteNotifications()
        return true
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken token: Data) {
        Task { await Inbox.register(token, kind: "alert") }
    }
}
