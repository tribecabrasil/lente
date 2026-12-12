import SwiftUI

/// O sinal de enquadramento: mini-mapa, luz colorida e uma instrução curta.
/// Substitui a imagem da câmera — a pessoa sabe onde está sem se ver.
struct FramingIndicatorView: View {
    let reading: FramingReading

    private var color: Color { Theme.color(for: reading.status) }

    var body: some View {
        HStack(spacing: 9) {
            FramingMiniMap(reading: reading)
                .frame(width: 21, height: 37)
            Circle()
                .fill(color)
                .frame(width: 9, height: 9)
                .shadow(color: color.opacity(0.9), radius: reading.status.isGood ? 5 : 2)
            Text(reading.status.text)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.94))
                .lineLimit(1)
                .fixedSize()
        }
        .padding(.leading, 9)
        .padding(.trailing, 15)
        .padding(.vertical, 5)
        .background(Capsule(style: .circular).fill(color.opacity(0.15)))
        .overlay(Capsule(style: .circular).strokeBorder(color.opacity(0.5), lineWidth: 1))
        .animation(.easeOut(duration: 0.18), value: reading.status)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Enquadramento")
        .accessibilityValue(reading.status.text)
    }
}

/// Desenho abstrato do quadro vertical: a elipse tracejada é a zona ideal e a
/// elipse cheia é onde o rosto está agora. Nenhuma imagem da câmera aparece.
struct FramingMiniMap: View {
    let reading: FramingReading
    var rules: FramingRules = .standard

    var body: some View {
        Canvas { context, size in
            let frame = CGRect(origin: .zero, size: size).insetBy(dx: 0.75, dy: 0.75)
            let outline = Path(roundedRect: frame, cornerRadius: 3.5)

            let target = VerticalCrop.denormalize(rules.targetZone, in: frame)
            context.stroke(
                Path(ellipseIn: target),
                with: .color(.white.opacity(0.4)),
                style: StrokeStyle(lineWidth: 1, dash: [2, 2])
            )

            if let face = reading.face {
                var clipped = context
                clipped.clip(to: outline)
                clipped.fill(
                    Path(ellipseIn: VerticalCrop.denormalize(face, in: frame)),
                    with: .color(Theme.color(for: reading.status))
                )
            }

            context.stroke(outline, with: .color(.white.opacity(0.6)), lineWidth: 1.2)
        }
        .animation(.linear(duration: 0.12), value: reading.face)
    }
}

/// Faixa fina no topo da janela, logo abaixo da lente, com a cor do sinal.
/// Fica na visão periférica de quem está olhando para a câmera.
struct StatusStrip: View {
    let status: FramingStatus
    let isActive: Bool

    var body: some View {
        Rectangle()
            .fill(isActive ? Theme.color(for: status) : Color.white.opacity(0.12))
            .frame(height: 4)
            .shadow(color: isActive ? Theme.color(for: status).opacity(0.7) : .clear, radius: 6, y: 2)
            .animation(.easeOut(duration: 0.18), value: status)
            .accessibilityHidden(true)
    }
}

/// Marcas laterais na linha de leitura do teleprompter, na cor do sinal:
/// o aviso de enquadramento fica exatamente onde os olhos estão.
struct ReadLineMarkers: View {
    let color: Color

    var body: some View {
        HStack {
            marker.rotationEffect(.degrees(0))
            Spacer()
            marker.rotationEffect(.degrees(180))
        }
        .padding(.horizontal, 12)
        .frame(height: 16)
        .accessibilityHidden(true)
    }

    private var marker: some View {
        Triangle()
            .fill(color)
            .frame(width: 11, height: 16)
            .shadow(color: color.opacity(0.8), radius: 4)
    }

    /// Triângulo apontando para a direita.
    private struct Triangle: Shape {
        func path(in rect: CGRect) -> Path {
            var path = Path()
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.closeSubpath()
            return path
        }
    }
}
