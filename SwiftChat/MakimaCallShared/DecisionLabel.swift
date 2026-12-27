import SwiftUI

/// White to approve, only an outline to decline. The same in the notification and in the app.
struct DecisionLabel: View {
    let text: String
    let isFilled: Bool

    var body: some View {
        Text(text)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(isFilled ? .black : .white)
            .frame(maxWidth: .infinity)
            .frame(height: 40)
            .background { if isFilled { Capsule().fill(.white) } else { Capsule().strokeBorder(.white.opacity(0.55), lineWidth: 1.2) } }
            .contentShape(Capsule())
    }
}
