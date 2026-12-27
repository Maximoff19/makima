import SwiftUI

/// Makima's mark with red light in front of it, rising from the bottom edge of the call's
/// notification, and very faint characters over both.
/// iOS does not let a Live Activity animate on its own, so the characters only move on to
/// another arrangement when `moment` changes.
struct CallBackdrop<Mark: View>: View {
    let moment: Double
    /// Behind the light, at the leading edge.
    @ViewBuilder let mark: Mark

    var body: some View {
        ZStack {
            Color.black
            mark.frame(maxWidth: .infinity, alignment: .leading)
            LinearGradient(stops: [
                .init(color: .clear, location: 0.1),
                .init(color: Color(red: 0.74, green: 0.03, blue: 0.1).opacity(0.28), location: 0.6),
                .init(color: Color(red: 0.93, green: 0.1, blue: 0.09).opacity(0.7), location: 1),
            ], startPoint: .top, endPoint: .bottom)
            Canvas { context, size in
                // Smaller characters than in the call: this is only a strip.
                var context = context
                let scale = 0.55
                context.scaleBy(x: scale, y: scale)
                AsciiEmbers.draw(in: context, size: CGSize(width: size.width / scale, height: size.height / scale),
                                 time: moment)
            }
            .opacity(0.16)
            .blendMode(.plusLighter)
        }
        .accessibilityHidden(true)
    }
}
