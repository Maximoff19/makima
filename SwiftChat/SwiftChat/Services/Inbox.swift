import ActivityKit
import Combine
import UIKit
import UserNotifications

/// Something Makima sent on her own: a permission she needs, an alert, or the result of a scheduled task.
struct Notice: Codable, Identifiable, Equatable {
    struct Conversation: Codable, Equatable {
        struct Line: Codable, Equatable {
            let role: String
            let content: String
            let at: Date
        }

        let id: String
        let title: String
        let model: String
        let messages: [Line]
    }

    let id: String
    let kind: String
    let title: String
    let body: String
    let status: String
    let created: Double
    let chat: Conversation?

    /// The server gives up after eight minutes.
    var isWaiting: Bool { kind == "approval" && status == "pending" && Date().timeIntervalSince1970 - created < 480 }
}

struct InboxNews: Codable {
    let cursor: Int
    /// The server already sends these as Apple notifications, so the app must not repeat them.
    let push: Bool
    let notices: [Notice]
}

/// Receives what Makima sends on her own and answers her permission requests.
@MainActor
final class Inbox: ObservableObject {
    static let shared = Inbox()

    /// Waiting for an answer, oldest first.
    @Published private(set) var approvals: [Notice] = []
    @Published private(set) var decisionError: String?

    private static let cursorKey = "makima.inbox.cursor"
    private static let chatsKey = "makima.inbox.chats"
    private static let pushKey = "makima.inbox.push"

    private(set) var isWorking = false
    private var activityQueue: Task<Void, Never>?

    static var usesPush: Bool { UserDefaults.standard.bool(forKey: pushKey) }

    static var url: URL? {
        let cursor = UserDefaults.standard.integer(forKey: cursorKey)
        return URL(string: "https://\(AppConfig.shared.apiHost)/v1/inbox?after=\(cursor)&wait=true")
    }

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()

    /// Wires the notification's buttons. Runs at every launch, also when iOS starts the app without its window.
    func start() {
        ApprovalControls.decide = { [weak self] id, approved in await self?.decide(id, approved: approved) }
        Task {
            for await token in Activity<MakimaWorkAttributes>.pushToStartTokenUpdates {
                await Self.register(token, kind: "start")
            }
        }
    }

    // MARK: - Receiving

    /// False when the data is not a list of notices.
    func receive(_ data: Data) -> Bool {
        guard let news = try? Self.decoder.decode(InboxNews.self, from: data) else { return false }
        let defaults = UserDefaults.standard
        // The first contact brings old notices along: only what still waits matters.
        let isFirst = defaults.object(forKey: Self.cursorKey) == nil
        defaults.set(news.cursor, forKey: Self.cursorKey)
        defaults.set(news.push, forKey: Self.pushKey)
        for notice in news.notices {
            if notice.kind == "approval" {
                if notice.isWaiting { ask(notice, push: news.push) }
            } else if !isFirst {
                if let chat = notice.chat { store(chat) }
                if !news.push { NotificationService.notify(notice) }
            }
        }
        NotificationCenter.default.post(name: .inboxChatsArrived, object: nil)
        return true
    }

    /// Kept on disk until the chat list takes them: iOS may have started the app without its window.
    private func store(_ chat: Notice.Conversation) {
        var waiting = Self.storedChats
        waiting.append(chat)
        UserDefaults.standard.set(try? JSONEncoder().encode(waiting), forKey: Self.chatsKey)
    }

    private static var storedChats: [Notice.Conversation] {
        UserDefaults.standard.data(forKey: chatsKey).flatMap { try? JSONDecoder().decode([Notice.Conversation].self, from: $0) } ?? []
    }

    static func takeChats() -> [Notice.Conversation] {
        defer { UserDefaults.standard.removeObject(forKey: chatsKey) }
        return storedChats
    }

    // MARK: - Approvals

    private func ask(_ notice: Notice, push: Bool) {
        guard !approvals.contains(where: { $0.id == notice.id }) else { return }
        approvals.append(notice)
        if !push { showOnLockScreen(notice) }  // With push the server opened it.
        Task {
            try? await Task.sleep(for: .seconds(max(1, 480 - (Date().timeIntervalSince1970 - notice.created))))
            forget(notice.id)
        }
    }

    /// Requests can expire while the app sleeps.
    func dropExpired() {
        for notice in approvals where !notice.isWaiting { forget(notice.id) }
    }

    func decide(_ id: String, approved: Bool) async {
        decisionError = nil
        guard let url = URL(string: "https://\(AppConfig.shared.apiHost)/v1/inbox/\(id)/decision"),
              let (_, response) = try? await URLSession.shared.data(for: Self.post(url, ["approved": approved])),
              (response as? HTTPURLResponse)?.statusCode == 200 else {
            decisionError = "No se pudo enviar. Revisa tu conexión e inténtalo de nuevo."
            return
        }
        forget(id)
        await activityQueue?.value
    }

    private func forget(_ id: String) {
        approvals.removeAll { $0.id == id }
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [id])
        enqueue { [self] in
            for activity in Activity<MakimaWorkAttributes>.activities where activity.content.state.approvalID == id {
                if isWorking {
                    await activity.update(ActivityContent(state: .init(), staleDate: nil))
                } else {
                    await activity.end(nil, dismissalPolicy: .immediate)
                }
            }
        }
    }

    // MARK: - Lock screen

    /// iOS lets an app open a Live Activity only while it is on screen, so this one opens when the user
    /// leaves with an answer on its way. A request that comes later takes it over.
    func beginWork() {
        guard !isWorking, !Self.usesPush, ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        isWorking = true
        guard Activity<MakimaWorkAttributes>.activities.isEmpty else { return }
        _ = try? Activity.request(attributes: MakimaWorkAttributes(), content: ActivityContent(state: .init(), staleDate: nil))
    }

    func endWork() {
        isWorking = false
        enqueue {
            for activity in Activity<MakimaWorkAttributes>.activities where activity.content.state.approvalID.isEmpty {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
    }

    private func showOnLockScreen(_ notice: Notice) {
        let state = MakimaWorkAttributes.ContentState(approvalID: notice.id, title: notice.title,
                                                      detail: String(notice.body.prefix(200)))
        let content = ActivityContent(state: state, staleDate: Date(timeIntervalSince1970: notice.created + 480),
                                      relevanceScore: 100)
        enqueue {
            let open = Activity<MakimaWorkAttributes>.activities
            guard !open.contains(where: { $0.content.state.approvalID == notice.id }) else { return }
            if let working = open.first(where: { $0.content.state.approvalID.isEmpty }) {
                await working.update(content, alertConfiguration: AlertConfiguration(
                    title: "\(notice.title)", body: "\(state.detail)", sound: .default))
            } else if (try? Activity.request(attributes: MakimaWorkAttributes(), content: content)) == nil {
                NotificationService.notify(notice)  // The app is closed: a normal notification, with the same two buttons.
            }
        }
    }

    /// Changes run one after another, or a late one could overwrite a newer state.
    private func enqueue(_ work: @escaping () async -> Void) {
        activityQueue = Task { [activityQueue] in
            await activityQueue?.value
            await work()
        }
    }

    // MARK: - Server

    static func register(_ token: Data, kind: String) async {
        guard let url = URL(string: "https://\(AppConfig.shared.apiHost)/v1/inbox/devices") else { return }
        let text = token.map { String(format: "%02x", $0) }.joined()
        _ = try? await URLSession.shared.data(for: post(url, ["kind": kind, "token": text]))
    }

    /// Reads strict mode, or changes it. Nil when the server did not answer.
    static func strictMode(set value: Bool? = nil) async -> Bool? {
        guard let url = URL(string: "https://\(AppConfig.shared.apiHost)/v1/inbox/settings") else { return nil }
        var request = post(url, ["strict": value ?? false])
        request.httpMethod = value == nil ? "GET" : "PUT"
        if value == nil { request.httpBody = nil }
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return (try? JSONDecoder().decode([String: Bool].self, from: data))?["strict"]
    }

    private static func post(_ url: URL, _ body: [String: Any]) -> URLRequest {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 20
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(AppConfig.shared.apiKey)", forHTTPHeaderField: "Authorization")
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        return request
    }
}

extension Notification.Name {
    static let inboxChatsArrived = Notification.Name("makima.inbox.chats")
}
