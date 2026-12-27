import SwiftUI

/// Strict mode lives on the server, which is what holds the commands. The switch shows what the server says.
struct StrictModeToggle: View {
    @State private var isStrict: Bool?
    @State private var isSending = false
    @State private var failed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Toggle("Modo estricto", isOn: Binding(get: { isStrict ?? false }, set: { change(to: $0) }))
                .disabled(isStrict == nil || isSending)
            if failed {
                Button("No se pudo conectar con el servidor. Reintentar") { Task { await load() } }
                    .font(.caption)
                    .disabled(isSending)
            }
        }
        .task { await load() }
    }

    private func load() async {
        isStrict = await Inbox.strictMode() ?? isStrict
        failed = isStrict == nil
    }

    private func change(to value: Bool) {
        let previous = isStrict
        isStrict = value
        isSending = true
        Task {
            let saved = await Inbox.strictMode(set: value)
            isStrict = saved ?? previous
            failed = saved == nil
            isSending = false
        }
    }
}
