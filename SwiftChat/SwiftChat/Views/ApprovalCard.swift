import SwiftUI

/// The permission request while the app is open: the same card as on the lock screen.
struct ApprovalCard: View {
    @ObservedObject private var inbox = Inbox.shared
    @State private var isSending = false

    var body: some View {
        if let request = inbox.approvals.first {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top, spacing: 12) {
                    Image("makima-mark")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 36, height: 36)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(request.title).font(.headline)
                        Text(request.body)
                            .font(.system(.footnote, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.65))
                            .lineLimit(6)
                            .textSelection(.enabled)
                    }
                }
                if let error = inbox.decisionError {
                    Text(error).font(.footnote).foregroundStyle(Color(hex: "FF6B60"))
                }
                HStack(spacing: 10) {
                    Button { send(request.id, false) } label: { DecisionLabel(text: "Declinar", isFilled: false) }
                    Button { send(request.id, true) } label: { DecisionLabel(text: "Aprobar", isFilled: true) }
                }
                .buttonStyle(.plain)
                .disabled(isSending)
                .opacity(isSending ? 0.5 : 1)
            }
            .foregroundStyle(.white)
            .padding(16)
            .background {
                ZStack {
                    Color.black
                    LinearGradient(colors: [.clear, Color(red: 0.93, green: 0.1, blue: 0.09).opacity(0.45)],
                                   startPoint: .top, endPoint: .bottom)
                }
            }
            .clipShape(.rect(cornerRadius: 26))
            .overlay { RoundedRectangle(cornerRadius: 26).strokeBorder(.white.opacity(0.12)) }
            .padding(.horizontal, 14)
            .padding(.top, 6)
            .transition(.move(edge: .top).combined(with: .opacity))
        }
    }

    private func send(_ id: String, _ approved: Bool) {
        isSending = true
        Task {
            await inbox.decide(id, approved: approved)
            isSending = false
        }
    }
}
