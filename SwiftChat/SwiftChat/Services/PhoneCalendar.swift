import Combine
import CryptoKit
import EventKit
import Foundation

/// The JSON inside a ```calendar block, written by Makima.
struct CalendarEntry: Decodable, Equatable {
    let type: String
    let title: String
    let start: String
    var end: String?
    var location: String?
    var notes: String?
    var alarm_minutes: Double?
    var `repeat`: String?

    var isReminder: Bool { type == "reminder" }
    var isAllDay: Bool { start.count == 10 }
    var startDate: Date? { Self.date(start) }
    var endDate: Date? { end.flatMap(Self.date) }

    static func parse(_ json: String) -> CalendarEntry? {
        guard let entry = try? JSONDecoder().decode(CalendarEntry.self, from: Data(json.utf8)),
              ["event", "reminder"].contains(entry.type), !entry.title.isEmpty, entry.startDate != nil else { return nil }
        return entry
    }

    /// Local time without a zone, as the server asks for; a zone is respected if it comes.
    private static func date(_ text: String) -> Date? {
        if let exact = try? Date(text, strategy: .iso8601) { return exact }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        for format in ["yyyy-MM-dd'T'HH:mm", "yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd"] {
            formatter.dateFormat = format
            if let date = formatter.date(from: text) { return date }
        }
        return nil
    }
}

/// Saves Makima's events in Calendar and her reminders in Reminders, once each.
@MainActor
final class PhoneCalendar: ObservableObject {
    static let shared = PhoneCalendar()

    enum State: String { case saved, denied, failed }

    @Published private var states: [String: State] = [:]
    private static let savedKey = "makima.calendar.saved"
    private let store = EKEventStore()
    private var running: Set<String> = []

    private static func key(_ json: String) -> String {
        SHA256.hash(data: Data(json.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    func state(of json: String) -> State? {
        let key = Self.key(json)
        if let state = states[key] { return state }
        return (UserDefaults.standard.stringArray(forKey: Self.savedKey) ?? []).contains(key) ? .saved : nil
    }

    /// Only for an answer that just arrived: old chats must not fill the calendar again.
    func saveEntries(in answer: String) {
        for case .calendar(let json, true) in ChartMarkdown.parts(of: answer) {
            Task { await save(json) }
        }
    }

    func save(_ json: String) async {
        let key = Self.key(json)
        guard state(of: json) != .saved, !running.contains(key), let entry = CalendarEntry.parse(json) else { return }
        running.insert(key)
        defer { running.remove(key) }
        do {
            let granted = entry.isReminder ? try await store.requestFullAccessToReminders()
                : try await store.requestWriteOnlyAccessToEvents()
            guard granted else { return states[key] = .denied }
            if entry.isReminder { try add(reminder: entry) } else { try add(event: entry) }
            states[key] = .saved
            let saved = (UserDefaults.standard.stringArray(forKey: Self.savedKey) ?? []) + [key]
            UserDefaults.standard.set(Array(saved.suffix(500)), forKey: Self.savedKey)
        } catch {
            states[key] = .failed
        }
    }

    private func add(event entry: CalendarEntry) throws {
        guard let start = entry.startDate, let calendar = store.defaultCalendarForNewEvents else { throw CocoaError(.fileNoSuchFile) }
        let event = EKEvent(eventStore: store)
        event.calendar = calendar
        event.title = entry.title
        event.isAllDay = entry.isAllDay
        event.startDate = start
        event.endDate = max(entry.endDate ?? start.addingTimeInterval(entry.isAllDay ? 0 : 3600), start)
        event.location = entry.location
        event.notes = entry.notes
        if let minutes = entry.alarm_minutes { event.addAlarm(EKAlarm(relativeOffset: -60 * minutes)) }
        if let rule = Self.rule(entry.repeat) { event.addRecurrenceRule(rule) }
        try store.save(event, span: .futureEvents)
    }

    private func add(reminder entry: CalendarEntry) throws {
        guard let start = entry.startDate, let calendar = store.defaultCalendarForNewReminders() else { throw CocoaError(.fileNoSuchFile) }
        let reminder = EKReminder(eventStore: store)
        reminder.calendar = calendar
        reminder.title = entry.title
        reminder.notes = entry.notes
        reminder.dueDateComponents = Calendar.current.dateComponents(
            entry.isAllDay ? [.year, .month, .day] : [.year, .month, .day, .hour, .minute], from: start)
        if !entry.isAllDay { reminder.addAlarm(EKAlarm(absoluteDate: start)) }
        if let rule = Self.rule(entry.repeat) { reminder.addRecurrenceRule(rule) }
        try store.save(reminder, commit: true)
    }

    private static func rule(_ name: String?) -> EKRecurrenceRule? {
        let frequencies: [String: EKRecurrenceFrequency] = ["daily": .daily, "weekly": .weekly, "monthly": .monthly, "yearly": .yearly]
        return name.flatMap { frequencies[$0] }.map { EKRecurrenceRule(recurrenceWith: $0, interval: 1, end: nil) }
    }
}
