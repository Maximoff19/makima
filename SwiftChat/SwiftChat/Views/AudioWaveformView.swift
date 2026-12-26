import SwiftUI

/// Live recording waveform: separate rounded white bars, newest on the right, scrolling left.
struct AudioWaveformView: View {
    let levels: [CGFloat]
    var barWidth: CGFloat = 3
    var spacing: CGFloat = 3
    var minBarHeight: CGFloat = 3

    var body: some View {
        GeometryReader { geometry in
            let count = max(1, Int((geometry.size.width + spacing) / (barWidth + spacing)))
            let visible = Array(levels.suffix(count))
            let bars = Array(repeating: CGFloat(0), count: max(0, count - visible.count)) + visible
            HStack(alignment: .center, spacing: spacing) {
                ForEach(bars.indices, id: \.self) { index in
                    Capsule()
                        .fill(Color.white)
                        .frame(width: barWidth, height: max(minBarHeight, bars[index] * geometry.size.height))
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height, alignment: .trailing)
        }
        .animation(.linear(duration: 0.08), value: levels)
        .accessibilityLabel("Grabando")
    }
}
