import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

@main
struct MakimaCallActivityBundle: WidgetBundle {
    var body: some Widget {
        MakimaCallActivity()
        MakimaWorkActivity()
    }
}

/// "En llamada con Makima", with a timer and buttons to mute and hang up.
struct MakimaCallActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: CallActivityAttributes.self) { context in
            HStack(spacing: 12) {
                // The mark itself is in the backdrop, under the red light.
                Color.clear.frame(width: 40, height: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text("En llamada con Makima")
                        .font(.headline)
                    HStack(spacing: 5) {
                        Text(context.state.status.label(isMuted: context.state.isMuted))
                        Text("·")
                        CallTimer(startedAt: context.attributes.startedAt)
                    }
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.65))
                }
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                Spacer(minLength: 4)
                MuteButton(isMuted: context.state.isMuted)
                HangUpButton()
            }
            .foregroundStyle(.white)
            .padding(16)
            .background {
                CallBackdrop(moment: context.state.status.moment) { MakimaMark(size: 40).padding(.leading, 16) }
            }
            .activityBackgroundTint(.black)
            .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { MakimaMark(size: 40).padding(.leading, 4) }
                DynamicIslandExpandedRegion(.center) {
                    VStack(spacing: 2) {
                        Text("En llamada con Makima").font(.headline)
                        Text(context.state.status.label(isMuted: context.state.isMuted))
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.65))
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    CallTimer(startedAt: context.attributes.startedAt).font(.subheadline)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack(spacing: 28) {
                        MuteButton(isMuted: context.state.isMuted)
                        HangUpButton()
                    }
                }
            } compactLeading: {
                MakimaMark(size: 22)
            } compactTrailing: {
                CallTimer(startedAt: context.attributes.startedAt).font(.caption2)
            } minimal: {
                MakimaMark(size: 22)
            }
        }
    }
}

private extension CallStatus {
    /// Each state shows the embers at a different point of their climb.
    var moment: Double {
        switch self {
        case .connecting: 100
        case .listening: 101.5
        case .thinking: 103
        case .speaking: 104.5
        }
    }
}

struct MakimaMark: View {
    let size: CGFloat

    var body: some View {
        Image("makima-mark")
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// Counts on its own, without updates from the app.
private struct CallTimer: View {
    let startedAt: Date

    var body: some View {
        // The hidden text sets the width: a timer alone takes all the space it is offered.
        Text("00:00")
            .monospacedDigit()
            .hidden()
            .overlay(alignment: .leading) {
                Text(timerInterval: startedAt...startedAt.addingTimeInterval(86_400), countsDown: false)
                    .monospacedDigit()
                    .minimumScaleFactor(0.6)
            }
            .accessibilityLabel("Duración de la llamada")
    }
}

private struct MuteButton: View {
    let isMuted: Bool

    var body: some View {
        Button(intent: ToggleCallMuteIntent()) {
            CallIcon(systemImage: isMuted ? "mic.slash.fill" : "mic.fill", color: isMuted ? .black : .white,
                     background: isMuted ? .white : .white.opacity(0.18))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isMuted ? "Activar micrófono" : "Silenciar micrófono")
    }
}

private struct HangUpButton: View {
    var body: some View {
        Button(intent: HangUpCallIntent()) {
            CallIcon(systemImage: "phone.down.fill", color: .white, background: .red)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Colgar")
    }
}

private struct CallIcon: View {
    let systemImage: String
    let color: Color
    let background: Color

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: 18, weight: .semibold))
            .foregroundStyle(color)
            .frame(width: 46, height: 46)
            .background(background, in: Circle())
            .contentShape(Circle())
    }
}
