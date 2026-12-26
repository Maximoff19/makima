import SwiftUI

/// Lights rising from the bottom edge: a soft white wash with amber, crimson and
/// orange curtains that sway and grow with `energy` (0...1).
struct AuroraGlow: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var energy: Double

    private struct Curtain {
        let color: Color
        /// Horizontal center and width as fractions of the screen width.
        let x: Double
        let width: Double
        let speed: Double
        let phase: Double
    }

    private static let amber = Color(red: 1, green: 0.62, blue: 0.1)
    private static let crimson = Color(red: 0.84, green: 0.08, blue: 0.16)
    private static let orange = Color(red: 1, green: 0.3, blue: 0.1)

    private static let curtains = [
        Curtain(color: amber, x: 0.16, width: 0.62, speed: 0.42, phase: 0),
        Curtain(color: crimson, x: 0.50, width: 0.70, speed: 0.33, phase: 2.1),
        Curtain(color: orange, x: 0.84, width: 0.66, speed: 0.38, phase: 4.2),
        // Narrow folds inside the wide ones give the light its curtain look.
        Curtain(color: orange, x: 0.66, width: 0.24, speed: 0.71, phase: 1.3),
        Curtain(color: crimson, x: 0.32, width: 0.26, speed: 0.63, phase: 3.4),
        Curtain(color: amber, x: 0.05, width: 0.22, speed: 0.57, phase: 5.0),
    ]

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { timeline in
            AuroraCanvas(
                time: reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 10_000),
                energy: energy
            )
        }
        .animation(.easeOut(duration: 0.35), value: energy)
        .allowsHitTesting(false)
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    /// Animatable so changes of energy glide instead of jumping.
    private struct AuroraCanvas: View, Animatable {
        var time: Double
        var energy: Double

        var animatableData: Double {
            get { energy }
            set { energy = newValue }
        }

        var body: some View {
            Canvas { context, size in
                glow(&context, color: Color(white: 0.85), opacity: 0.24 + 0.08 * energy,
                     center: CGPoint(x: size.width * 0.56, y: size.height * 1.02),
                     radii: CGSize(width: size.width * 1.15, height: size.height * 0.5))

                context.blendMode = .plusLighter
                for curtain in AuroraGlow.curtains {
                    let sway = sin(time * curtain.speed + curtain.phase)
                    let breath = 0.5 + 0.5 * sin(time * curtain.speed * 1.7 + curtain.phase * 2)
                    let isFold = curtain.width < 0.4
                    let height = size.height * ((isFold ? 0.20 : 0.24) + 0.05 * breath + 0.20 * energy)
                    glow(&context, color: curtain.color,
                         opacity: (isFold ? 0.10 : 0.16) + 0.06 * breath + 0.26 * energy,
                         center: CGPoint(x: size.width * (curtain.x + 0.07 * sway), y: size.height * 1.02),
                         radii: CGSize(width: size.width * curtain.width * (1 + 0.12 * energy), height: height))
                }
            }
        }

        /// An elliptical light with a bell-shaped falloff: cheaper than a live blur of this size.
        private func glow(_ context: inout GraphicsContext, color: Color, opacity: Double, center: CGPoint, radii: CGSize) {
            let stops = stride(from: 0.0, through: 1.0, by: 0.1).map { distance in
                let bell = (exp(-4 * distance * distance) - exp(-4)) / (1 - exp(-4))
                return Gradient.Stop(color: color.opacity(opacity * bell), location: distance)
            }
            var layer = context
            layer.translateBy(x: center.x, y: center.y)
            layer.scaleBy(x: radii.width / radii.height, y: 1)
            let circle = CGRect(x: -radii.height, y: -radii.height, width: radii.height * 2, height: radii.height * 2)
            layer.fill(Path(ellipseIn: circle), with: .radialGradient(
                Gradient(stops: stops), center: .zero, startRadius: 0, endRadius: radii.height
            ))
        }
    }
}
