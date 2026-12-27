import SwiftUI

/// The card of an event or reminder, with whether the iPhone really saved it.
struct CalendarBlockView: View {
    let json: String
    let closed: Bool
    @ObservedObject private var calendar = PhoneCalendar.shared
    @Environment(\.openURL) private var openURL

    var body: some View {
        if closed, let entry = CalendarEntry.parse(json), let start = entry.startDate {
            HStack(spacing: 14) {
                VStack(spacing: 0) {
                    Text(start, format: .dateTime.month(.abbreviated))
                        .font(.caption2.weight(.semibold))
                        .textCase(.uppercase)
                        .foregroundStyle(Color(hex: "FF3B30"))
                    Text(start, format: .dateTime.day()).font(.title2.weight(.semibold))
                }
                .frame(width: 44)
                VStack(alignment: .leading, spacing: 3) {
                    Text(entry.title).font(.subheadline.weight(.semibold))
                    Text(when(entry, start)).font(.footnote).foregroundStyle(.white.opacity(0.6))
                    status(entry)
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(.white)
            .environment(\.locale, Locale(identifier: "es"))
            .padding(14)
            .background(.white.opacity(0.06), in: .rect(cornerRadius: 18))
        } else {
            Label(closed ? "No se pudo leer el evento" : "Preparando evento…", systemImage: "calendar")
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.45))
        }
    }

    private func when(_ entry: CalendarEntry, _ start: Date) -> String {
        let style = Date.FormatStyle(locale: Locale(identifier: "es")).weekday(.wide)
        var text = entry.isAllDay ? start.formatted(style) + ", todo el día" : start.formatted(style.hour().minute())
        if let end = entry.endDate, !entry.isAllDay, !entry.isReminder {
            text += " – " + end.formatted(Date.FormatStyle(locale: Locale(identifier: "es")).hour().minute())
        }
        let repeats = ["daily": "cada día", "weekly": "cada semana", "monthly": "cada mes", "yearly": "cada año"]
        return text + (entry.repeat.flatMap { repeats[$0] }.map { " · " + $0 } ?? "")
    }

    @ViewBuilder private func status(_ entry: CalendarEntry) -> some View {
        let place = entry.isReminder ? "Recordatorios" : "Calendario"
        switch calendar.state(of: json) {
        case .saved:
            Label("Guardado en \(place)", systemImage: "checkmark").font(.footnote).foregroundStyle(.white.opacity(0.8))
        case .denied:
            Button("Permitir el acceso en Ajustes") {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            }
            .font(.footnote.weight(.semibold))
        case .failed, nil:
            Button("Agregar a \(place)") { Task { await calendar.save(json) } }
                .font(.footnote.weight(.semibold))
        }
    }
}
