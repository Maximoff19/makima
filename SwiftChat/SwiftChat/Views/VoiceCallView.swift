import AVFoundation
import Combine
import SwiftUI

/// Full-screen call with Makima: her portrait, a live transcript under it and warm lights below.
struct VoiceCallView: View {
    static var voiceHint: String { voiceHint(for: Locale.preferredLanguages.first ?? "en") }

    /// The app speaks Spanish but iOS Settings follow the iPhone's language, so the path does too.
    static func voiceHint(for language: String) -> String {
        let path = language.hasPrefix("es")
            ? "Ajustes › Accesibilidad › Lectura y voz › Voces › Español"
            : "Settings › Accessibility › Read & Speak › Voices › Spanish"
        return "Para que Makima suene mejor, descargá Paulina o Mónica en versión mejorada en \(path)."
    }

    @EnvironmentObject private var viewModel: ChatViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var call = VoiceCallModel()

    var body: some View {
        CallScreen(call: call, speaker: call.speaker, workLabel: workLabel, reduceMotion: reduceMotion, isHangingUp: call.isOver)
            .background { Color.black.ignoresSafeArea() }
            .preferredColorScheme(.dark)
            .onAppear { call.start(chat: viewModel) }
            .onDisappear { call.hangUp() }
            // The call goes on in the background; only a phone call, which takes the audio, ends it.
            .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification).receive(on: DispatchQueue.main)) { note in
                let type = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
                if type == AVAudioSession.InterruptionType.began.rawValue { call.hangUp() }
            }
            // However the call ends. The button stays red for a moment before the screen closes,
            // or a quick tap would never show it.
            .task(id: call.isOver) {
                guard call.isOver else { return }
                try? await Task.sleep(for: .milliseconds(250))
                dismiss()
            }
    }

    /// What Makima is doing right now ("Buscando", "Consultando memoria").
    private var workLabel: String? {
        guard viewModel.isLoading, let activity = viewModel.currentChat?.messages.last?.agentActivity,
              activity.stage != .waiting else { return nil }
        return activity.caption
    }
}

private struct CallScreen: View {
    @ObservedObject var call: VoiceCallModel
    @ObservedObject var speaker: SpeechSpeaker
    let workLabel: String?
    let reduceMotion: Bool
    let isHangingUp: Bool

    @State private var wordPulse = false

    var body: some View {
        ZStack {
            AuroraGlow(energy: energy)
            AsciiEmbers(energy: energy)

            VStack(spacing: 0) {
                Button(action: call.takeTurn) {
                    TalkingPortrait(isTalking: speaker.isAudible && !reduceMotion)
                        .frame(maxWidth: 440)
                        // Its background is black: only the figure adds light over the glow.
                        .blendMode(.screen)
                        .scaleEffect(reduceMotion ? 1 : 1 + 0.03 * energy)
                        .animation(.spring(response: 0.3, dampingFraction: 0.6), value: energy)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(call.phase == .speaking ? "Interrumpir a Makima" : "Makima")

                // Fixed height: the figure stays put however long the sentence is.
                transcript
                    .font(.subheadline)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 300)
                    .frame(height: 150, alignment: .top)
            }
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 14) {
                hint
                controls
            }
            .padding(.bottom, 12)
        }
        .onChange(of: speaker.spokenLength) { wordPulse.toggle() }
        .sensoryFeedback(.selection, trigger: call.isMuted)
        .sensoryFeedback(trigger: call.phase) { _, phase in
            phase == .listening ? .impact(weight: .light) : nil
        }
    }

    /// Native Liquid Glass controls, within reach of the thumb: mute on the left, hang up on the right.
    private var controls: some View {
        HStack {
            // Filled while muted, so it is clear at a glance that Makima cannot hear.
            Button(call.isMuted ? "Activar micrófono" : "Silenciar micrófono",
                   systemImage: call.isMuted ? "mic.slash.fill" : "mic.fill", action: call.toggleMute)
                .buttonStyle(CallButtonStyle(tint: call.isMuted ? .white : nil, icon: call.isMuted ? .black : .white))
            Spacer()
            Button("Colgar", systemImage: "phone.down.fill", action: call.hangUp)
                .buttonStyle(CallButtonStyle(tint: isHangingUp ? .red : nil, pressedTint: .red))
        }
        .padding(.horizontal, 36)
    }

    @ViewBuilder
    private var transcript: some View {
        switch call.phase {
        case .connecting:
            CallCaption(text: "Llamando")
        case .listening:
            Text(call.isMuted ? "Micrófono silenciado" : "Te escucho…").opacity(0.6)
        case .thinking:
            VStack(spacing: 10) {
                if !call.heard.isEmpty { Text(call.heard).lineLimit(4) }
                CallCaption(text: workLabel ?? "Pensando")
            }
        case .speaking:
            let caption = CallSpeech.caption(of: speaker.text, spokenLength: speaker.spokenLength)
            // The words to come are dimmed but laid out, so lines never jump.
            Text("\(Text(caption.spoken))\(Text(caption.upcoming).foregroundStyle(.white.opacity(0.35)))")
                .minimumScaleFactor(0.7)
        case .failed(let message):
            Text(message)
        }
    }

    @ViewBuilder
    private var hint: some View {
        if !speaker.hasGoodVoice {
            Text(VoiceCallView.voiceHint)
                .font(.caption2)
                .multilineTextAlignment(.center)
                .foregroundStyle(.white.opacity(0.55))
                .padding(.horizontal, 32)
        }
    }

    /// How alive the lights are: the voice while listening, each word while Makima speaks.
    private var energy: Double {
        switch call.phase {
        case .connecting, .failed: 0
        case .listening: 0.1 + 0.9 * call.level
        case .thinking: 0.3
        case .speaking: wordPulse ? 0.85 : 0.55
        }
    }
}

private struct CallCaption: View {
    let text: String

    var body: some View {
        Text(text)
            .italic()
            .phaseAnimator([0.4, 0.85]) { content, opacity in
                content.opacity(opacity)
            } animation: { _ in .easeInOut(duration: 0.9) }
    }
}

/// A round Liquid Glass button that can change its tint while pressed.
private struct CallButtonStyle: ButtonStyle {
    var tint: Color?
    var pressedTint: Color?
    var icon: Color = .white

    func makeBody(configuration: Configuration) -> some View {
        let color = configuration.isPressed ? pressedTint ?? tint : tint
        configuration.label
            .labelStyle(.iconOnly)
            .font(.system(size: 23, weight: .semibold))
            .foregroundStyle(icon)
            .frame(width: 64, height: 64)
            .contentShape(Circle())
            .glassEffect(.regular.tint(color).interactive(), in: Circle())
            .animation(.easeOut(duration: 0.12), value: color)
    }
}
