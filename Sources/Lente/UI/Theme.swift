import SwiftUI

/// Cores e estilos compartilhados. O app é sempre escuro, como um estúdio.
enum Theme {
    static let background = Color.black
    static let panel = Color(white: 0.085)
    static let hairline = Color.white.opacity(0.09)
    static let textSecondary = Color.white.opacity(0.58)
    static let textTertiary = Color.white.opacity(0.36)

    static let good = Color(red: 0.19, green: 0.82, blue: 0.35)
    static let warn = Color(red: 1.00, green: 0.71, blue: 0.16)
    static let lost = Color(red: 1.00, green: 0.33, blue: 0.29)
    static let record = Color(red: 1.00, green: 0.23, blue: 0.19)

    /// Cor do sinal de enquadramento: verde, âmbar ou vermelho.
    static func color(for status: FramingStatus) -> Color {
        switch status {
        case .good: good
        case .adjust: warn
        case .searching: lost
        }
    }
}

/// Botão redondo e discreto, só com ícone.
struct IconButtonStyle: ButtonStyle {
    var size: CGFloat = 30
    var isActive = false

    func makeBody(configuration: Configuration) -> some View {
        IconButtonBody(configuration: configuration, size: size, isActive: isActive)
    }

    private struct IconButtonBody: View {
        let configuration: ButtonStyleConfiguration
        let size: CGFloat
        let isActive: Bool
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .font(.system(size: size * 0.44, weight: .semibold))
                .foregroundStyle(isActive ? Color.black : Color.white.opacity(0.92))
                .frame(width: size, height: size)
                .background(Circle().fill(fill))
                .contentShape(Circle())
                .opacity(isEnabled ? 1 : 0.35)
        }

        private var fill: Color {
            if isActive { return .white.opacity(configuration.isPressed ? 0.75 : 0.92) }
            return .white.opacity(configuration.isPressed ? 0.22 : 0.11)
        }
    }
}

/// Botão de texto em cápsula, usado no editor e nos avisos.
struct CapsuleButtonStyle: ButtonStyle {
    var prominent = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12.5, weight: .semibold))
            .foregroundStyle(prominent ? Color.black : Color.white.opacity(0.92))
            .padding(.horizontal, 13)
            .padding(.vertical, 6)
            .background(Capsule().fill(fill(pressed: configuration.isPressed)))
            .contentShape(Capsule())
    }

    private func fill(pressed: Bool) -> Color {
        if prominent { return .white.opacity(pressed ? 0.75 : 0.94) }
        return .white.opacity(pressed ? 0.22 : 0.12)
    }
}

extension View {
    /// Cartão flutuante escuro para avisos sobre o teleprompter.
    func floatingCard() -> some View {
        self
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color(white: 0.13))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Theme.hairline, lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.5), radius: 16, y: 6)
    }
}
