import SwiftUI

/// Characters that rise from the aurora like embers. Round craters open among them, with a dense
/// rim, and everything thins out and vanishes once it leaves the light.
struct AsciiEmbers: View {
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
    /// Share of the screen the characters can climb, and where in that climb they start to vanish.
    private static let reach = 0.58
    private static let fadeStart = 0.22
    private static let craterCount = 7

    static func draw(in context: GraphicsContext, size: CGSize, time: Double) {
        let glyphs = ramp.map {
            context.resolve(Text($0).font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(Color.white))
        }
        let height = size.height * reach
        let craters = (0..<craterCount).map { crater($0, time: time, width: size.width, height: height) }
        var context = context

        for row in 0..<Int(height / cell.height) {
            let climbed = (Double(row) + 0.5) * cell.height
            let progress = climbed / height
            let light = 1 - smoothstep(fadeStart, 1, progress)
            for column in 0...Int(size.width / cell.width) {
                let x = (Double(column) + 0.5) * cell.width
                // Sampling lower as time passes makes the whole texture climb.
                // The bend hides the square grid that the noise is made of.
                let bend = 16 * sin(climbed / 34 + time * 0.3), lift = 14 * sin(x / 41)
                var density = noise((x + bend) / 46, (climbed + lift - time * 26) / 60)
                density = 0.7 * density + 0.3 * noise(x / 17 + 40, (climbed - time * 40) / 22)
                for crater in craters {
                    let distance = hypot(x - crater.x, climbed - crater.y) / crater.radius
                    guard distance < 1.5 else { continue }
                    // Empty floor, raised rim, and back to the plain around it.
                    density *= 1 - crater.depth * (1 - smoothstep(0.62, 0.9, distance))
                    density += crater.depth * 0.6 * exp(-pow((distance - 1) / 0.16, 2))
                }
                // Each character leaves at its own height, so the edge crumbles instead of ending in a line.
                let survives = light - 0.55 * (1 - light) * hash(column, row)
                let strength = min(1, max(0, (density - 0.3) / 0.7)) * max(0, survives)
                guard strength > 0.04 else { continue }
                context.opacity = 0.1 + 0.5 * strength
                context.draw(glyphs[min(ramp.count - 1, Int(strength * Double(ramp.count)))],
                             at: CGPoint(x: x, y: size.height - climbed))
            }
        }
    }

    /// Each crater is born at the bottom, widens while it climbs, and starts over somewhere else.
    private static func crater(_ index: Int, time: Double, width: Double, height: Double)
        -> (x: Double, y: Double, radius: Double, depth: Double) {
        let age = time / (11 + 5 * hash(index, 1)) + hash(index, 2)
        let turn = Int(age)
        let progress = age - Double(turn)
        let x = width * hash(index * 31 + turn, 3) + 12 * sin(time * 0.5 + Double(index))
        return (x, height * (1.1 * progress - 0.05), 20 + 38 * hash(index * 17 + turn, 4) * (0.5 + progress),
                smoothstep(0, 0.12, progress))
    }

    private static func smoothstep(_ start: Double, _ end: Double, _ value: Double) -> Double {
        let t = min(1, max(0, (value - start) / (end - start)))
        return t * t * (3 - 2 * t)
    }

    /// A fixed random number (0..<1) for each pair.
    private static func hash(_ a: Int, _ b: Int) -> Double {
        var bits = UInt64(bitPattern: Int64(a)) &* 0x9E37_79B9_7F4A_7C15 ^ UInt64(bitPattern: Int64(b)) &* 0xC2B2_AE3D_27D4_EB4F
        bits = (bits ^ (bits >> 30)) &* 0xBF58_476D_1CE4_E5B9
        bits = (bits ^ (bits >> 27)) &* 0x94D0_49BB_1331_11EB
        return Double((bits ^ (bits >> 31)) >> 11) / Double(1 << 53)
    }

    /// Smooth random hills (0...1).
    private static func noise(_ x: Double, _ y: Double) -> Double {
        let column = Int(x.rounded(.down)), row = Int(y.rounded(.down))
        let across = smoothstep(0, 1, x - Double(column)), up = smoothstep(0, 1, y - Double(row))
        let bottom = hash(column, row) * (1 - across) + hash(column + 1, row) * across
        let top = hash(column, row + 1) * (1 - across) + hash(column + 1, row + 1) * across
        return bottom * (1 - up) + top * up
    }
}
