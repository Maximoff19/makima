//
//  MessageInputView.swift
//  SwiftChat
//
//  Created on 03/25/26.
//  Copyright © 2026 Sacha Servan-Schreiber. All rights reserved.
//

import AVFoundation
import PhotosUI
import SwiftUI

/// Floating Liquid Glass input: attachments on the left, text field (or live
/// waveform while dictating) in the middle, and call / mic / send / stop on the right.
struct MessageInputView: View {
    @Binding var messageText: String
    @ObservedObject var viewModel: SwiftChat.ChatViewModel
    let onCall: () -> Void
    let onSettings: () -> Void

    @ObservedObject private var settings = SettingsManager.shared
    @ObservedObject private var catalog = ModelCatalog.shared
    @StateObject private var recorder = AudioRecorder()
    @FocusState private var isFocused: Bool
    /// Bumped after each send to rebuild the text field and drop any pending keyboard text.
    @State private var inputResetID = 0
    @State private var isTranscribing = false
    @State private var showDocumentPicker = false
    @State private var showPhotoPicker = false
    @State private var showCamera = false
    @State private var showCameraPermissionAlert = false
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var dictationError: String?

    private var hasText: Bool { !messageText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var hasAttachments: Bool { !viewModel.pendingAttachments.isEmpty }

    /// How far the bar sinks into the home indicator's area, leaving 16 pt under it.
    /// Zero on iPhones with a home button, which have no such area.
    @State private var restingDrop: CGFloat = 0

    var body: some View {
        VStack(spacing: 8) {
            // The orb only exists once voice mode is on in Settings.
            if settings.voiceModeEnabled {
                VoiceOrb().padding(.bottom, 8)
            }
            if !suggestions.isEmpty {
                SlashMenu(suggestions: suggestions, onSelect: choose)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            } else if let note = viewModel.sideNote, note.chatID == viewModel.currentChat?.id {
                SideNoteCard(note: note) { viewModel.sideNote = nil }
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
            if hasAttachments {
                AttachmentPreviewBar(
                    attachments: viewModel.pendingAttachments,
                    thumbnails: viewModel.pendingImageThumbnails,
                    onRemove: { viewModel.removePendingAttachment(id: $0) }
                )
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
            GlassEffectContainer(spacing: 10) {
                HStack(alignment: .bottom, spacing: 10) {
                    leadingButton
                    centerField
                    trailingButtons
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 6)
        // Near the screen's edge at rest, just above the keyboard while typing.
        .padding(.bottom, isFocused ? 8 : -restingDrop)
        .animation(.snappy(duration: 0.25), value: isFocused)
        .animation(.snappy(duration: 0.25), value: recorder.isRecording)
        .animation(.snappy(duration: 0.25), value: isTranscribing)
        .animation(.snappy(duration: 0.25), value: hasText)
        .animation(.snappy(duration: 0.25), value: suggestions.map(\.id))
        .animation(.snappy(duration: 0.25), value: viewModel.sideNote)
        .animation(.snappy(duration: 0.25), value: hasAttachments)
        .animation(.snappy(duration: 0.25), value: viewModel.isLoading)
        .onChange(of: viewModel.shouldFocusInput) { _, shouldFocus in
            guard shouldFocus else { return }
            isFocused = true
            viewModel.shouldFocusInput = false
        }
        .onDisappear { recorder.cancel() }
        // Not earlier: before the view is on screen the window has no insets yet.
        .task {
            let window = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
            restingDrop = max(0, (window?.safeAreaInsets.bottom ?? 0) - 16)
        }
        .photosPicker(isPresented: $showPhotoPicker, selection: $photoItems, matching: .images)
        .onChange(of: photoItems) { _, items in loadPhotos(items) }
        .sheet(isPresented: $showDocumentPicker) {
            DocumentPickerView { url, fileName in
                viewModel.addDocumentAttachment(url: url, fileName: fileName)
            }
        }
        .fullScreenCover(isPresented: $showCamera) {
            CameraPickerView { image in
                if let data = image.jpegData(compressionQuality: CGFloat(Constants.Attachments.imageCompressionQuality)) {
                    viewModel.addImageAttachment(data: data, fileName: "Camera Photo.jpg")
                }
            }
            .ignoresSafeArea()
        }
        .alert("Cámara", isPresented: $showCameraPermissionAlert) {
            Button("Abrir Ajustes") {
                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
            }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text("Makima necesita la cámara para tomar la foto. Activala en Ajustes → Makima → Cámara.")
        }
        .alert("Makima", isPresented: showsError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(dictationError ?? viewModel.attachmentError ?? "")
        }
    }

    private var showsError: Binding<Bool> {
        Binding(
            get: { dictationError != nil || viewModel.attachmentError != nil },
            set: { if !$0 { dictationError = nil; viewModel.attachmentError = nil } }
        )
    }

    // MARK: - Pieces

    @ViewBuilder
    private var leadingButton: some View {
        if recorder.isRecording {
            circleButton("xmark", label: "Cancelar dictado") {
                recorder.cancel()
                BackgroundAudioController.shared.refresh()
            }
        } else {
            Menu {
                Button("Fotos", systemImage: "photo.on.rectangle") { showPhotoPicker = true }
                Button("Cámara", systemImage: "camera", action: openCamera)
                Button("Archivos", systemImage: "folder") { showDocumentPicker = true }
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 46, height: 46)
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive(), in: Circle())
            .disabled(isTranscribing)
            .accessibilityLabel("Adjuntar")
        }
    }

    @ViewBuilder
    private var centerField: some View {
        if recorder.isRecording {
            AudioWaveformView(levels: recorder.levels)
                .frame(height: 26)
                .padding(.horizontal, 18)
                .frame(maxWidth: .infinity, minHeight: 46)
                .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 24))
        } else if isTranscribing {
            HStack(spacing: 10) {
                ProgressView().tint(.white)
                Text("Transcribiendo…").foregroundStyle(.white.opacity(0.6))
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 46)
            .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 24))
        } else {
            TextField("", text: $messageText, prompt: Text(placeholder).foregroundStyle(.white.opacity(0.5)), axis: .vertical)
                .lineLimit(1...6)
                .focused($isFocused)
                .id(inputResetID)
                .foregroundStyle(.white)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .glassEffect(.regular.interactive(), in: RoundedRectangle(cornerRadius: 24))
        }
    }

    @ViewBuilder
    private var trailingButtons: some View {
        if recorder.isRecording {
            circleButton("stop.fill", label: "Detener grabación", action: finishDictation)
        } else if viewModel.isLoading, SlashCommand.parse(messageText)?.command != .btw {
            circleButton("stop.fill", label: "Stop generating") { viewModel.cancelGeneration() }
        } else {
            if !hasText {
                if !hasAttachments {
                    circleButton("phone.fill", label: "Llamar a Makima") {
                        isFocused = false
                        onCall()
                    }
                    .disabled(isTranscribing)
                }
                circleButton("mic.fill", label: "Dictar", action: startDictation)
                    .disabled(isTranscribing)
            }
            if hasText || hasAttachments {
                circleButton("arrow.up", label: "Send message", action: send)
                    .disabled(viewModel.isProcessingAttachment || isTranscribing)
            }
        }
    }

    private func circleButton(_ systemImage: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 46, height: 46)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: Circle())
        .accessibilityLabel(label)
        .transition(.scale.combined(with: .opacity))
    }

    // MARK: - Response mode

    private var placeholder: String {
        let id = viewModel.activeModelID
        return id == AIModel.standardID ? "Mensaje" : "Mensaje · \(ModelCatalog.shared.model(id).name)"
    }

    // MARK: - Sending

    private func send() {
        if let (command, argument) = SlashCommand.parse(messageText) { return run(command, argument) }
        // Another chat may still be answering; keep the draft instead of losing it.
        guard !viewModel.chats.contains(where: { $0.hasActiveStream }) else { return }
        viewModel.sendMessage(text: messageText)
        clearInput()
    }

    private func clearInput() {
        messageText = ""
        // The keyboard can commit pending autocorrect text after the binding is cleared,
        // which puts the sent text back; clear again on the next run loop.
        inputResetID += 1
        DispatchQueue.main.async { messageText = "" }
    }

    // MARK: - Slash commands

    private var suggestions: [SlashSuggestion] {
        recorder.isRecording || isTranscribing ? [] : SlashSuggestion.matching(messageText, catalog: catalog)
    }

    private func choose(_ suggestion: SlashSuggestion) {
        switch suggestion.action {
        case .run(let command): run(command, "")
        case .fill(let text): messageText = text
        case .useModel(let id):
            clearInput()
            viewModel.useModel(id)
        }
    }

    private func run(_ command: SlashCommand, _ argument: String) {
        // Without its text the command stays in the input, waiting for it.
        if command.takesText, argument.isEmpty {
            messageText = "/\(command.rawValue) "
            return
        }
        if command == .model {
            // Sent instead of tapped: take the first match, or leave the text to be corrected.
            if let match = suggestions.first { choose(match) }
            return
        }
        clearInput()
        switch command {
        case .clear: viewModel.clearChat()
        case .btw: viewModel.askAside(argument)
        case .compact: viewModel.compactContext(focus: argument)
        case .retry: viewModel.regenerateLastResponse()
        case .copy: UIPasteboard.general.string = viewModel.messages.last { $0.role == .assistant }?.content
        case .call: isFocused = false; onCall()
        case .config: onSettings()
        case .model: break
        }
    }

    // MARK: - Dictation

    private func startDictation() {
        isFocused = false
        VoicePlaybackService.shared.stop()
        Task {
            do {
                try await recorder.start()
            } catch {
                dictationError = error.localizedDescription
            }
        }
    }

    private func finishDictation() {
        let wav = recorder.stop()
        BackgroundAudioController.shared.refresh()
        guard let wav else { return }
        isTranscribing = true
        Task {
            defer { isTranscribing = false }
            do {
                let text = try await TranscriptionService.transcribe(wav: wav)
                guard !text.isEmpty else { return }
                messageText += (messageText.isEmpty || messageText.last?.isWhitespace == true ? "" : " ") + text
            } catch {
                dictationError = "No se pudo transcribir el audio. Probá de nuevo."
            }
        }
    }

    // MARK: - Attachments

    private func openCamera() {
        // Asking first avoids presenting a picker that iOS will only kill.
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            showCamera = true
        case .notDetermined:
            Task {
                if await AVCaptureDevice.requestAccess(for: .video) { showCamera = true } else { showCameraPermissionAlert = true }
            }
        default:
            showCameraPermissionAlert = true
        }
    }

    private func loadPhotos(_ items: [PhotosPickerItem]) {
        guard !items.isEmpty else { return }
        photoItems = []
        for (index, item) in items.enumerated() {
            Task {
                guard let data = try? await item.loadTransferable(type: Data.self) else { return }
                viewModel.addImageAttachment(data: data, fileName: items.count > 1 ? "Photo \(index + 1).jpg" : "Photo.jpg")
            }
        }
    }
}
