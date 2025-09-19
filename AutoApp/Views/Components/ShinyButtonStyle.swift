import SwiftUI

struct ShinyCapsuleButtonStyle: ButtonStyle {
    var base1 = Color(hex: "3B82F6")
    var base2 = Color(hex: "2563EB")

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundColor(.white)
            .padding(.horizontal, 28)
            .padding(.vertical, 14)
            .background(background(configuration.isPressed))
            .overlay(shineOverlay.opacity(configuration.isPressed ? 0.6 : 1.0))
            .overlay(strokeOverlay.blendMode(.plusLighter).opacity(0.6))
            .shadow(color: base1.opacity(0.35), radius: 16, x: 0, y: 10)
            .scaleEffect(configuration.isPressed ? 0.98 : 1.0)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }

    private func background(_ pressed: Bool) -> some View {
        Capsule(style: .continuous)
            .fill(LinearGradient(
                colors: pressed ? [base2, base1] : [base1, base2],
                startPoint: .topLeading, endPoint: .bottomTrailing
            ))
    }

    private var shineOverlay: some View {
        Capsule(style: .continuous)
            .fill(
                LinearGradient(
                    colors: [Color.white.opacity(0.45), Color.white.opacity(0.08), .clear],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                )
            )
            .mask(
                Capsule(style: .continuous)
                    .stroke(lineWidth: 1)
                    .blur(radius: 4)
            )
    }

    private var strokeOverlay: some View {
        Capsule(style: .continuous)
            .strokeBorder(
                LinearGradient(
                    colors: [Color.white.opacity(0.35), Color.white.opacity(0.0)],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                ), lineWidth: 1
            )
    }
}

