import SwiftUI

/// Waves of characters that spread upward from the bottom of the aurora, like sound leaving
/// Makima, and dissolve before they leave the light.
struct AsciiWaves: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var energy: Double

    var body: some View {
        // Fifteen steps a second are plenty for characters, and keep a long call cool.
        TimelineView(.animation(minimumInterval: 1 / 15, paused: reduceMotion)) { timeline in
            let time = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 10_000)
            Canvas { context, size in Self.draw(in: context, size: size, time: time) }
        }
        // Energy only fades the layer: redrawing it for every spoken word would be wasteful.
        .opacity(0.18 + 0.13 * energy)
        .animation(.easeInOut(duration: 0.6), value: energy)
        .blendMode(.plusLighter)
        .allowsHitTesting(false)
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    private static let ramp = [".", "·", ":", "-", "=", "+", "*", "%", "#", "@"]
    private static let cell = CGSize(width: 10, height: 13)
    /// Share of the screen the waves can climb, and where in that climb they start to vanish.
    private static let reach = 0.58
    private static let fadeStart = 0.22
    /// Points between two crests, and how many of them a wave climbs each second.
    private static let spacing = 92.0
    private static let speed = 34.0

    static func draw(in context: GraphicsContext, size: CGSize, time: Double) {
        let glyphs = ramp.map {
            context.resolve(Text($0).font(.system(size: 11, weight: .semibold, design: .monospaced)).foregroundStyle(.white))
        }
        let height = size.height * reach
        var context = context

        for row in 0..<Int(height / cell.height) {
            let climbed = (Double(row) + 0.5) * cell.height
            let fade = min(1, max(0, (climbed / height - fadeStart) / (1 - fadeStart)))
            let light = 1 - fade * fade * (3 - 2 * fade)
            for column in 0...Int(size.width / cell.width) {
                let x = (Double(column) + 0.5) * cell.width
                // Rings around a point under the screen, bent so they ripple instead of looking drawn.
                let distance = hypot(x - size.width / 2, climbed + 60)
                    + 11 * sin(x / 37 + time * 0.8) + 7 * sin(x / 19 - time * 1.1 + climbed / 50)
                let phase = (distance - time * speed) / spacing
                // 0 right at a crest, 1 just before the next: a bright front with a tail that thins out.
                let behind = 1 - (phase - phase.rounded(.down))
                let density = pow(1 - behind, 2.4) * (0.75 + 0.25 * sin(x / 53 - time * 0.6))
                // Each character leaves at its own height, so the edge crumbles instead of ending in a line.
                let grain = abs(sin(Double(column) * 12.9898 + Double(row) * 78.233) * 43758.5453).truncatingRemainder(dividingBy: 1)
                let strength = density * max(0, light - 0.55 * (1 - light) * grain)
                guard strength > 0.03 else { continue }
                context.opacity = 0.1 + 0.55 * strength
                context.draw(glyphs[min(ramp.count - 1, Int(strength * Double(ramp.count)))],
                             at: CGPoint(x: x, y: size.height - climbed))
            }
        }
    }
}
