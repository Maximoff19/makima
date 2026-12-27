import SwiftUI

/// Light rising from the bottom edge. One continuous mesh of reds, from ember to crimson, whose
/// colors melt into each other, sway slowly and grow with `energy` (0...1).
struct AuroraGlow: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var energy: Double

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { timeline in
            AuroraMesh(
                time: reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 10_000),
                energy: energy
            )
        }
        .animation(.easeInOut(duration: 0.6), value: energy)
        .allowsHitTesting(false)
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

/// Animatable so changes of energy glide instead of jumping.
struct AuroraMesh: View, Animatable {
    var time: Double
    var energy: Double

    var animatableData: Double {
        get { energy }
        set { energy = newValue }
    }

    private static let columns = 5
    /// Light left at each row, from the top edge (none) to the bottom one: a bell, not a ramp.
    private static let falloff = [0, 0.05, 0.22, 0.58, 1]
    /// Neighbors are close in hue, and the last one leads back to the first.
    private static let palette = [
        Color(red: 1, green: 0.32, blue: 0.08),
        Color(red: 0.96, green: 0.18, blue: 0.09),
        Color(red: 0.88, green: 0.08, blue: 0.11),
        Color(red: 0.74, green: 0.03, blue: 0.12),
        Color(red: 0.93, green: 0.12, blue: 0.09),
    ]

    var body: some View {
        GeometryReader { screen in
            MeshGradient(width: Self.columns, height: Self.falloff.count, points: points, colors: colors,
                         smoothsColors: true, colorSpace: .perceptual)
                .frame(height: screen.size.height * (0.46 + 0.16 * energy))
                .frame(maxHeight: .infinity, alignment: .bottom)
        }
    }

    private var points: [SIMD2<Float>] {
        let last = Self.falloff.count - 1
        return (0...last).flatMap { row in
            (0..<Self.columns).map { column in
                var x = Double(column) / Double(Self.columns - 1)
                var y = Double(row) / Double(last)
                let phase = Double(column) * 1.7 + Double(row) * 0.9
                // The border stays put; everything inside drifts.
                if column > 0, column < Self.columns - 1 { x += 0.05 * sin(time * 0.31 + phase) }
                if row > 0, row < last { y += 0.055 * sin(time * 0.43 + phase * 1.3) }
                return SIMD2(Float(x), Float(y))
            }
        }
    }

    private var colors: [Color] {
        Self.falloff.flatMap { light in
            (0..<Self.columns).map { column in
                let breath = 0.88 + 0.12 * sin(time * 0.6 + Double(column) * 1.4)
                return hue(at: time * 0.07 + Double(column) * 0.62).opacity(light * breath * (0.42 + 0.40 * energy))
            }
        }
    }

    /// Walks around the palette without steps.
    private func hue(at position: Double) -> Color {
        let count = Double(Self.palette.count)
        let wrapped = position.truncatingRemainder(dividingBy: count)
        let index = Int(wrapped)
        return Self.palette[index].mix(with: Self.palette[(index + 1) % Self.palette.count], by: wrapped - Double(index))
    }
}
