import SwiftUI

struct ShinyWideButtonStyle: ButtonStyle {
    var color1 = Color(hex: "3B82F6")
    var color2 = Color(hex: "2563EB")

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundColor(.white)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
            .background(background(configuration.isPressed))
            .overlay(shimmerOverlay.opacity(configuration.isPressed ? 0.6 : 1.0))
            .overlay(strokeOverlay.blendMode(.plusLighter).opacity(0.6))
            .cornerRadius(12)
            .shadow(color: color1.opacity(0.35), radius: 16, x: 0, y: 10)
            .scaleEffect(configuration.isPressed ? 0.98 : 1.0)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }

    private func background(_ pressed: Bool) -> some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(LinearGradient(colors: pressed ? [color2, color1] : [color1, color2], startPoint: .topLeading, endPoint: .bottomTrailing))
    }

    private var shimmerOverlay: some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(LinearGradient(colors: [Color.white.opacity(0.45), Color.white.opacity(0.08), .clear], startPoint: .topLeading, endPoint: .bottomTrailing))
            .mask(RoundedRectangle(cornerRadius: 12).stroke(lineWidth: 1).blur(radius: 4))
    }

    private var strokeOverlay: some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .strokeBorder(LinearGradient(colors: [Color.white.opacity(0.35), Color.white.opacity(0.0)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
    }
}

