import SwiftUI

/// What the app does by itself when a message starts with "/". Anything else, such as a skill,
/// goes to Makima as a normal message.
enum SlashCommand: String, CaseIterable {
    case clear, btw, compact, model, retry, copy, call, config

    var detail: String {
        switch self {
        case .clear: "Borrar los mensajes y dejar este chat limpio"
        case .btw: "Pregunta al margen, sin guardarla en el chat"
        case .compact: "Resumir el chat para liberar contexto"
        case .model: "Cambiar de modelo"
        case .retry: "Volver a responder el último mensaje"
        case .copy: "Copiar la última respuesta"
        case .call: "Llamar a Makima"
        case .config: "Abrir la configuración"
        }
    }

    var icon: String {
        switch self {
        case .clear: "eraser"
        case .btw: "bubble.left.and.bubble.right"
        case .compact: "arrow.down.right.and.arrow.up.left"
        case .model: "cpu"
        case .retry: "arrow.clockwise"
        case .copy: "doc.on.doc"
        case .call: "phone"
        case .config: "gearshape"
        }
    }

    /// Needs more text before it can run.
    var takesText: Bool { self == .btw || self == .model }

    /// The command that opens `text`, and what follows it.
    static func parse(_ text: String) -> (command: SlashCommand, argument: String)? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.hasPrefix("/") else { return nil }
        let parts = text.dropFirst().split(maxSplits: 1, whereSeparator: \.isWhitespace)
        guard let name = parts.first, let command = SlashCommand(rawValue: name.lowercased()) else { return nil }
        return (command, parts.count > 1 ? String(parts[1]) : "")
    }
}

/// One row of the list above the input.
struct SlashSuggestion: Identifiable {
    enum Action {
        case run(SlashCommand)
        case fill(String)
        case useModel(String)
    }

    let id: String
    let title: String
    let detail: String
    let icon: String
    let action: Action

    @MainActor
    static func matching(_ text: String, catalog: ModelCatalog) -> [SlashSuggestion] {
        guard text.hasPrefix("/"), !text.contains("\n") else { return [] }
        let typed = text.dropFirst().lowercased()

        if typed.hasPrefix("model ") {
            let query = typed.dropFirst(6).trimmingCharacters(in: .whitespaces)
            return catalog.engines.filter(\.ready).flatMap(\.models)
                .filter { query.isEmpty || $0.name.lowercased().contains(query) || $0.detail.lowercased().contains(query) }
                .map { SlashSuggestion(id: $0.id, title: $0.name, detail: $0.detail, icon: "cpu", action: .useModel($0.id)) }
        }
        guard !typed.contains(" ") else { return [] }

        let commands = SlashCommand.allCases.map {
            SlashSuggestion(id: $0.rawValue, title: "/\($0.rawValue)", detail: $0.detail, icon: $0.icon,
                            action: $0.takesText ? .fill("/\($0.rawValue) ") : .run($0))
        }
        let skills = catalog.skills.map {
            SlashSuggestion(id: "skill." + $0.name, title: "/\($0.name)", detail: $0.detail, icon: "sparkles",
                            action: .fill("/\($0.name) "))
        }
        let all = commands + skills
        guard !typed.isEmpty else { return all }
        // Names that start like the text first, then those that only contain it.
        return all.filter { $0.title.dropFirst().hasPrefix(typed) }
            + all.filter { !$0.title.dropFirst().hasPrefix(typed) && $0.title.contains(typed) }
    }
}

/// The list that opens upward from the input while a command is being typed.
struct SlashMenu: View {
    let suggestions: [SlashSuggestion]
    let onSelect: (SlashSuggestion) -> Void

    private static let rowHeight: CGFloat = 52

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(suggestions) { suggestion in
                    Button { onSelect(suggestion) } label: {
                        HStack(spacing: 12) {
                            Image(systemName: suggestion.icon)
                                .frame(width: 24)
                                .foregroundStyle(.white)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(suggestion.title).font(.subheadline.weight(.semibold))
                                Text(suggestion.detail).font(.caption).foregroundStyle(.white.opacity(0.6))
                            }
                            .lineLimit(1)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 16)
                        .frame(height: Self.rowHeight)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        .foregroundStyle(.white)
        .frame(height: min(CGFloat(suggestions.count), 5.5) * Self.rowHeight)
        .clipShape(RoundedRectangle(cornerRadius: 24))
        // See-through, with just enough shade to read the rows over the messages.
        .glassEffect(.clear.tint(.black.opacity(0.3)), in: RoundedRectangle(cornerRadius: 24))
    }
}

/// The answer of a command that stays out of the chat: /btw and /compact.
struct SideNote: Equatable {
    let id = UUID()
    let chatID: String
    let title: String
    var text: String?
}

struct SideNoteCard: View {
    let note: SideNote
    let onClose: () -> Void

    @State private var textHeight: CGFloat = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                Text(note.title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.6))
                    .lineLimit(2)
                Spacer()
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.caption.weight(.bold))
                        .frame(width: 32, height: 32)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Cerrar")
            }
            if let text = note.text {
                ScrollView {
                    Text(Self.styled(text))
                        .font(.subheadline)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { textHeight = $0 }
                }
                .scrollBounceBehavior(.basedOnSize)
                .frame(height: min(textHeight, 240))
            } else {
                ProgressView().tint(.white)
            }
        }
        .foregroundStyle(.white)
        .padding(.leading, 16)
        .padding([.trailing, .top], 8)
        .padding(.bottom, 14)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 24))
    }

    private static func styled(_ text: String) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        return (try? AttributedString(markdown: text, options: options)) ?? AttributedString(text)
    }
}
