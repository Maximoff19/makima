//
//  ChatView.swift
//  SwiftChat
//
//  Created on 03/25/26.
//  Copyright © 2026 Sacha Servan-Schreiber. All rights reserved.
//

import SwiftUI

// MARK: - ChatContainer

/// The chat on a black canvas, with the history drawer floating over it.
struct ChatContainer: View {
    @EnvironmentObject private var viewModel: SwiftChat.ChatViewModel
    @ObservedObject private var settings = SettingsManager.shared
    @ObservedObject private var catalog = ModelCatalog.shared

    @State private var isShowingHistory = false
    @State private var isSearchingChats = false
    @State private var searchText = ""
    @FocusState private var isSearchFocused: Bool
    @State private var isShowingSettings = false
    @State private var isCalling = false
    @State private var messageText = ""

    var body: some View {
        ZStack(alignment: .leading) {
            NavigationStack {
                chatArea
                    .navigationTitle(chatTitle)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbarBackground(.hidden, for: .navigationBar)
                    .toolbar { toolbarContent }
            }
            .blur(radius: isShowingHistory ? 14 : 0)

            if isShowingHistory { drawer }
        }
        .tint(.white)
        .preferredColorScheme(.dark)
        .sheet(isPresented: $isShowingSettings) { SettingsView() }
        .fullScreenCover(isPresented: $isCalling) { VoiceCallView() }
        .fullScreenCover(isPresented: $viewModel.showImageViewer) {
            ImageViewerOverlay(
                images: viewModel.imageViewerImages,
                initialIndex: viewModel.imageViewerIndex,
                onDismiss: { viewModel.showImageViewer = false }
            )
        }
        // A tapped "reply finished" notification opens its chat.
        .onReceive(NotificationCenter.default.publisher(for: .responseReminderOpened)) { _ in
            setHistory(false)
        }
    }

    private var chatTitle: String {
        guard let chat = viewModel.currentChat, !chat.isBlankChat, chat.title != Chat.placeholderTitle else { return "" }
        return chat.title
    }

    private var chatArea: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            // Ambient light rising from the bottom edge, behind the chat and the input.
            BottomGlow(intensity: 0.8, isThinking: viewModel.isLoading)
            ChatListView(
                isDarkMode: true,
                isLoading: viewModel.isLoading,
                viewModel: viewModel,
                messageText: $messageText,
                onCall: {
                    dismissKeyboard()
                    isCalling = true
                },
                onSettings: {
                    dismissKeyboard()
                    isShowingSettings = true
                }
            )
        }
        .onChange(of: viewModel.isLoading) { wasLoading, isLoading in
            // Voice follows the streaming feed; only a cancelled turn needs a hard stop.
            if wasLoading && !isLoading && viewModel.lastGenerationCancelled {
                VoicePlaybackService.shared.stop()
            }
        }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button { setHistory(true) } label: {
                Image("makima-eye")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 36, height: 32)
            }
            .opacity(isShowingHistory ? 0 : 1)
            .accessibilityLabel("Open sidebar")
        }
        // Plain icon: no Liquid Glass capsule behind the brand mark.
        .sharedBackgroundVisibility(.hidden)
        ToolbarItem(placement: .principal) {
            modePicker.opacity(isShowingHistory ? 0 : 1)
        }
        // Hidden while the drawer is open: the drawer has its own new-chat button.
        ToolbarItem(placement: .topBarTrailing) {
            if !isShowingHistory {
                Button(action: createNewChat) { Image(systemName: "square.and.pencil") }
                    .accessibilityLabel("New chat")
            }
        }
    }

    /// The model that answers, always in sight, with the chat's title under it.
    private var modePicker: some View {
        Menu {
            Section(viewModel.messages.isEmpty ? "Modelo de este chat" : "Otra IA abre un chat nuevo") {
                if let auto = catalog.engines.first(where: { $0.id == AIModel.autoID && $0.ready })?.models.first {
                    Toggle(isOn: Binding { viewModel.activeModelID == auto.id } set: { _ in viewModel.useModel(auto.id) }) {
                        Text(auto.name)
                        Text(auto.detail)
                    }
                }
                ForEach(catalog.engines.filter { $0.ready && $0.id != AIModel.autoID }) { engine in
                    Menu(engine.name) {
                        Picker(engine.name, selection: activeModel) {
                            ForEach(engine.models) { model in
                                VStack {
                                    Text(model.name)
                                    Text(model.detail)
                                }
                                .tag(model.id)
                            }
                        }
                        .pickerStyle(.inline)
                    }
                }
            }
        } label: {
            VStack(spacing: 1) {
                HStack(spacing: 5) {
                    Text(catalog.model(viewModel.activeModelID).name).font(.headline)
                    Image(systemName: "chevron.down")
                        .font(.caption2.weight(.bold))
                        .opacity(0.6)
                }
                if !chatTitle.isEmpty {
                    Text(chatTitle)
                        .font(.caption2)
                        .lineLimit(1)
                        .opacity(0.6)
                }
            }
            .foregroundStyle(.white)
            .frame(maxWidth: 210)
            .contentShape(Rectangle())
        }
        .accessibilityLabel("Response model")
        .accessibilityValue(catalog.model(viewModel.activeModelID).name)
        .task { await catalog.refresh() }
    }

    private var activeModel: Binding<String> {
        Binding { viewModel.activeModelID } set: { id in
            // The draft stays in the input: it is what the new chat will send.
            viewModel.useModel(id)
        }
    }

    // MARK: - History drawer

    @ViewBuilder
    private var drawer: some View {
        // Invisible tap target: tapping outside the drawer closes it.
        Color.black.opacity(0.001)
            .ignoresSafeArea()
            .onTapGesture { setHistory(false) }
            .zIndex(1)

        ChatHistoryView(viewModel: viewModel, onClose: { setHistory(false) }, searchText: searchText)
            .frame(maxWidth: 360)
            // zIndex keeps the view on top while it slides away.
            .transition(.move(edge: .leading).combined(with: .opacity))
            .zIndex(2)
            .simultaneousGesture(
                DragGesture(minimumDistance: 30).onEnded { value in
                    // Clearly horizontal and off the rows' own swipe distance.
                    if value.translation.width < -160, abs(value.translation.height) < 60 { setHistory(false) }
                }
            )

        historyControls
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            .padding(.horizontal, 20)
            .padding(.bottom, 12)
            .transition(.scale(scale: 0.6).combined(with: .opacity))
            .zIndex(3)
    }

    private var historyControls: some View {
        GlassEffectContainer(spacing: 12) {
            HStack(spacing: 12) {
                if isSearchingChats {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass").opacity(0.7)
                        TextField("", text: $searchText, prompt: Text("Buscar chats").foregroundStyle(.white.opacity(0.5)))
                            .focused($isSearchFocused)
                            .submitLabel(.search)
                            .autocorrectionDisabled()
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .frame(height: 56)
                    .glassEffect(.regular.interactive(), in: Capsule())

                    glassButton("xmark", label: "Cerrar búsqueda") { setSearching(false) }
                } else {
                    glassButton("gearshape", label: "Settings") { isShowingSettings = true }
                    Spacer()
                    glassButton("magnifyingglass", label: "Buscar chats") { setSearching(true) }
                    glassButton("square.and.pencil", label: "New chat") {
                        createNewChat()
                        setHistory(false)
                    }
                }
            }
        }
    }

    private func glassButton(_ systemImage: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 56, height: 56)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: Circle())
        .accessibilityLabel(label)
    }

    // MARK: - Actions

    private func createNewChat() {
        viewModel.createNewChat(focusInput: false)
        messageText = ""
    }

    private func setSearching(_ active: Bool) {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { isSearchingChats = active }
        if active {
            DispatchQueue.main.async { isSearchFocused = true }
        } else {
            searchText = ""
            isSearchFocused = false
        }
    }

    private func setHistory(_ visible: Bool) {
        if visible { dismissKeyboard() }
        withAnimation(.spring(response: 0.35, dampingFraction: 0.9)) { isShowingHistory = visible }
        if !visible { setSearching(false) }
    }

    private func dismissKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}

// MARK: - WelcomeView

struct WelcomeView: View {
    var body: some View {
        VStack(spacing: 12) {
            Image("makima-eye")
                .resizable()
                .scaledToFit()
                .frame(width: 230)
                .accessibilityHidden(true)
            Text("Háblale a")
                .font(.system(size: 15))
            Text("Makima")
                .font(.makimaWordmark(size: 44))
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onTapGesture {
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        }
    }
}

// MARK: - Helper Views

extension Font {
    /// The optional Awakenning font (see the README), or the system font when it is not installed.
    static func makimaWordmark(size: CGFloat) -> Font {
        let name = "AWAKENNINGPersonalUse"
        return UIFont(name: name, size: size) == nil
            ? .system(size: size * 0.8, weight: .bold)
            : .custom(name, fixedSize: size)
    }
}

/// A shape for custom corner rounding
struct RoundedCorner: Shape {
    var radius: CGFloat = .infinity
    var corners: UIRectCorner = .allCorners

    func path(in rect: CGRect) -> Path {
        let path = UIBezierPath(roundedRect: rect, byRoundingCorners: corners, cornerRadii: CGSize(width: radius, height: radius))
        return Path(path.cgPath)
    }
}

/// Extension for applying rounded corners to views
extension View {
    func corners(_ corners: UIRectCorner) -> some View {
        clipShape(RoundedCorner(radius: 15, corners: corners))
    }

    @ViewBuilder func `if`<Content: View>(_ condition: Bool, transform: (Self) -> Content) -> some View {
        if condition {
            transform(self)
        } else {
            self
        }
    }

}

// Helper extension to convert UIView.AnimationCurve to SwiftUI Animation
extension Animation {
    init(curve: UIView.AnimationCurve, duration: Double) {
        switch curve {
        case .easeInOut:
            self = .easeInOut(duration: duration)
        case .easeIn:
            self = .easeIn(duration: duration)
        case .easeOut:
            self = .easeOut(duration: duration)
        case .linear:
            self = .linear(duration: duration)
        @unknown default:
            self = .easeInOut(duration: duration)
        }
    }
}
