import SwiftUI
import ThinkingOrbsKit

/// The block above an answer with Makima's thoughts, remarks and tools. Open while Makima works,
/// folded into a summary once the answer arrives.
struct WorkStepsView: View {
    let steps: [WorkStep]
    /// True while Makima is still working and the answer hasn't arrived.
    let isWorking: Bool
    let duration: TimeInterval?
    var activity: AgentActivity? = nil

    @State private var isExpanded: Bool

    init(steps: [WorkStep], isWorking: Bool, duration: TimeInterval?, activity: AgentActivity? = nil) {
        self.steps = steps
        self.isWorking = isWorking
        self.duration = duration
        self.activity = activity
        _isExpanded = State(initialValue: isWorking)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                withAnimation(.snappy(duration: 0.3)) { isExpanded.toggle() }
            } label: {
                header
            }
            .buttonStyle(.plain)
            .accessibilityHint(isExpanded ? "Ocultar pasos" : "Ver pasos")

            if isExpanded {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(steps) { step in
                        WorkStepRow(step: step, isWorking: isWorking)
                    }
                }
                .padding(.leading, 12)
                .overlay(alignment: .leading) {
                    Rectangle()
                        .fill(.white.opacity(0.12))
                        .frame(width: 1)
                        .padding(.leading, 4)
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onChange(of: isWorking) { _, working in
            withAnimation(.snappy(duration: 0.35)) { isExpanded = working }
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            if isWorking {
                ThinkingOrb(state: .breathing, size: .px64, theme: .dark, displaySize: 22)
                ThinkingCaption(isSearching: false, activity: activity)
            } else {
                Image(systemName: "checkmark.circle")
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.55))
                Text(summary)
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.55))
            }
            Image(systemName: "chevron.right")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.white.opacity(0.4))
                .rotationEffect(.degrees(isExpanded ? 90 : 0))
            Spacer(minLength: 0)
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
    }

    private var summary: String {
        let onlyThinking = steps.allSatisfy { $0.kind == .thinking }
        let count = steps.count == 1 ? "1 paso" : "\(steps.count) pasos"
        guard let duration else { return onlyThinking ? "Pensó" : "Listo · \(count)" }
        let time = Self.format(duration)
        return onlyThinking ? "Pensó durante \(time)" : "Trabajó durante \(time) · \(count)"
    }

    private static func format(_ duration: TimeInterval) -> String {
        let seconds = max(1, Int(duration.rounded()))
        guard seconds >= 60 else { return "\(seconds) s" }
        let rest = seconds % 60
        return rest == 0 ? "\(seconds / 60) min" : "\(seconds / 60) min \(rest) s"
    }
}

private struct WorkStepRow: View {
    let step: WorkStep
    let isWorking: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            icon
                .frame(width: 14)
            VStack(alignment: .leading, spacing: 3) {
                Text(step.title)
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(step.kind == .tool ? 0.8 : 0.6))
                    .fixedSize(horizontal: false, vertical: true)
                if let detail = step.detail, !detail.isEmpty {
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.4))
                        .lineLimit(4)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    @ViewBuilder private var icon: some View {
        switch step.kind {
        case .thinking:
            Image(systemName: "sparkle")
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.4))
        case .narration:
            Image(systemName: "text.bubble")
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.4))
        case .tool:
            switch step.status {
            case .running where isWorking:
                ProgressView()
                    .controlSize(.mini)
                    .tint(.white.opacity(0.7))
            case .running:
                // The run stopped while this tool waited (e.g. for approval).
                Image(systemName: "pause.circle")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.5))
            case .done:
                Image(systemName: "checkmark.circle.fill")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.55))
            case .failed:
                Image(systemName: "xmark.circle.fill")
                    .font(.caption)
                    .foregroundStyle(.red.opacity(0.8))
            }
        }
    }
}
