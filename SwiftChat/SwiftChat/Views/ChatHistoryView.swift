import SwiftUI

/// Side drawer listing previous chats over a blurred background, without separators.
struct ChatHistoryView: View {
    @ObservedObject var viewModel: SwiftChat.ChatViewModel
    let onClose: () -> Void
    var searchText = ""

    @State private var renamingChat: Chat?
    @State private var newTitle = ""
    @State private var deletingChat: Chat?

    /// Chats with messages, filtered by the search query (title or any message text).
    private var chats: [Chat] {
        let history = viewModel.savedChats.filter { !$0.isBlankChat }
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return history }
        return history.filter { chat in
            chat.title.localizedCaseInsensitiveContains(query)
                || chat.messages.contains { $0.content.localizedCaseInsensitiveContains(query) }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Image("makima-logo")
                .resizable()
                .scaledToFit()
                // The logo has its own black backdrop; this blends it into the panel.
                .blendMode(.screen)
                .frame(height: 76)
                .padding(.horizontal, 8)
                .padding(.vertical, 8)
                .accessibilityLabel("Makima")

            if chats.isEmpty {
                Text(searchText.isEmpty ? "Todavía no hay chats" : "Sin resultados")
                    .opacity(0.6)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List {
                    ForEach(chats) { row(for: $0) }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .scrollEdgeEffectStyle(.soft, for: .all)
                // Keeps the last row clear of the floating buttons.
                .contentMargins(.bottom, 76, for: .scrollContent)
            }
        }
        .foregroundStyle(.white)
        .frame(maxHeight: .infinity, alignment: .top)
        .padding(.trailing, 60)
        // Blur panel with no hard right edge: it fades out softly into the chat.
        .background {
            Rectangle()
                .fill(.ultraThinMaterial)
                .overlay(Color.black.opacity(0.55))
                .mask(
                    LinearGradient(
                        stops: [
                            .init(color: .black, location: 0),
                            .init(color: .black, location: 0.7),
                            .init(color: .clear, location: 1),
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .ignoresSafeArea()
        }
        .tint(.white)
        .alert("Renombrar chat", isPresented: isPresented($renamingChat), presenting: renamingChat) { chat in
            TextField("Título", text: $newTitle)
            Button("Guardar") { viewModel.updateChatTitle(chat.id, newTitle: newTitle) }
            Button("Cancelar", role: .cancel) {}
        }
        .alert("¿Eliminar este chat?", isPresented: isPresented($deletingChat), presenting: deletingChat) { chat in
            Button("Eliminar", role: .destructive) { viewModel.deleteChat(chat.id) }
            Button("Cancelar", role: .cancel) {}
        } message: { chat in
            Text(chat.title)
        }
    }

    private func isPresented(_ chat: Binding<Chat?>) -> Binding<Bool> {
        Binding(get: { chat.wrappedValue != nil }, set: { if !$0 { chat.wrappedValue = nil } })
    }

    private func row(for chat: Chat) -> some View {
        let isCurrent = chat.id == viewModel.currentChat?.id
        return Button {
            viewModel.selectChat(chat)
            onClose()
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(chat.title == Chat.placeholderTitle ? "Sin título" : chat.title)
                    .font(.body.weight(isCurrent ? .bold : .regular))
                    .opacity(isCurrent ? 1 : 0.75)
                    .lineLimit(1)
                Text(chat.messages.last?.timestamp ?? chat.createdAt, style: .date)
                    .font(.caption)
                    .opacity(0.6)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 10)
            .padding(.horizontal, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("chat-row.\(chat.id)")
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .listRowInsets(EdgeInsets(top: 2, leading: 8, bottom: 2, trailing: 8))
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button("Eliminar", systemImage: "trash") { deletingChat = chat }
                .tint(.red)
        }
        .contextMenu {
            Button("Renombrar", systemImage: "pencil") {
                newTitle = chat.title
                renamingChat = chat
            }
            Button("Eliminar", systemImage: "trash", role: .destructive) { deletingChat = chat }
        }
    }
}
