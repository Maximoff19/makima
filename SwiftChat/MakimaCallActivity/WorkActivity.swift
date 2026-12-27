import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

/// Looks like the call's notification. When Makima needs a yes, it adds the two buttons.
struct MakimaWorkActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: MakimaWorkAttributes.self) { context in
            VStack(spacing: 12) {
                HStack(spacing: 12) {
                    // The mark itself is in the backdrop, under the red light.
                    Color.clear.frame(width: 40, height: 40)
                    WorkText(state: context.state, isStale: context.isStale)
                    Spacer(minLength: 0)
                }
                if context.canDecide { DecisionButtons(id: context.state.approvalID) }
            }
            .foregroundStyle(.white)
            .padding(16)
            .background {
                CallBackdrop(moment: context.canDecide ? 104.5 : 103) {
                    MakimaMark(size: 40).padding(16).frame(maxHeight: .infinity, alignment: .top)
                }
            }
            .activityBackgroundTint(.black)
            .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { MakimaMark(size: 40).padding(.leading, 4) }
                DynamicIslandExpandedRegion(.center) { WorkText(state: context.state, isStale: context.isStale) }
                DynamicIslandExpandedRegion(.bottom) {
                    if context.canDecide { DecisionButtons(id: context.state.approvalID).padding(.top, 4) }
                }
            } compactLeading: {
                MakimaMark(size: 22)
            } compactTrailing: {
                Image(systemName: context.canDecide ? "exclamationmark" : "ellipsis")
                    .accessibilityLabel(context.canDecide ? "Necesita tu permiso" : "Trabajando")
            } minimal: {
                MakimaMark(size: 22)
            }
        }
    }
}

private extension ActivityViewContext<MakimaWorkAttributes> {
    var canDecide: Bool { !state.approvalID.isEmpty && !isStale }
}

private struct WorkText: View {
    let state: MakimaWorkAttributes.ContentState
    let isStale: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(state.title).font(.headline).lineLimit(1)
            Text(isStale && !state.approvalID.isEmpty ? "El pedido venció. No se ejecutó nada." : state.detail)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.65))
                .lineLimit(2)
        }
        .minimumScaleFactor(0.8)
    }
}

private struct DecisionButtons: View {
    let id: String

    var body: some View {
        HStack(spacing: 10) {
            Button(intent: DeclineIntent(id: id)) { DecisionLabel(text: "Declinar", isFilled: false) }
            Button(intent: ApproveIntent(id: id)) { DecisionLabel(text: "Aprobar", isFilled: true) }
        }
        .buttonStyle(.plain)
    }
}
