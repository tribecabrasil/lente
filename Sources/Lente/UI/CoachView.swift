import SwiftUI

/// Tela "Preparar": antes de gravar, o app mostra a imagem da câmera e
/// orienta, um ajuste de cada vez, até o enquadramento ficar bom.
struct CoachView: View {
    @Environment(AppState.self) private var app

    private let spacing: CGFloat = 20
    private let sidePadding: CGFloat = 22

    var body: some View {
        GeometryReader { geometry in
            let previewWidth = min(290, max(170, geometry.size.width * 0.42))
            HStack(alignment: .top, spacing: spacing) {
                CoachPreview(session: app.engine.session, report: app.coach)
                    .frame(maxWidth: previewWidth)

                // Em janelas baixas, a coluna perde os textos de apoio; se ainda
                // assim não couber, passa a rolar. Nada fica por cima de nada.
                ViewThatFits(in: .vertical) {
                    column(compact: false)
                    column(compact: true)
                    ScrollView { column(compact: true) }
                        .scrollIndicators(.hidden)
                }
                .frame(maxWidth: 340, alignment: .leading)
            }
            .padding(.horizontal, sidePadding)
            .padding(.top, 6)
            .padding(.bottom, 16)
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
    }

    private func column(compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: compact ? 10 : 14) {
            header(compact: compact)
            AdviceCard(report: app.coach)
            checklist
            Spacer(minLength: 0)
            footer(compact: compact)
        }
    }

    private func header(compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("Preparar")
                .font(.system(size: compact ? 18 : 22, weight: .bold))
                .foregroundStyle(Color.white)
            if !compact {
                Text("Ajuste um ponto de cada vez, de cima para baixo.")
                    .font(.system(size: 12.5))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var checklist: some View {
        VStack(alignment: .leading, spacing: 9) {
            ForEach(app.coach.checks) { check in
                CoachCheckRow(
                    check: check,
                    isCurrent: check.topic == app.coach.pending?.topic,
                    detail: detail(for: check.topic)
                )
            }
        }
    }

    /// Medida ao vivo mostrada ao lado do ponto, quando existe.
    private func detail(for topic: CoachTopic) -> String? {
        guard topic == .angle, let angle = app.coach.screenAngle else { return nil }
        return "tela a \(angle)°"
    }

    private func footer(compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if !compact {
                Text("Na gravação a sua imagem some: ficam só o roteiro e o sinal verde.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button(app.coach.isReady ? "Estou pronto" : "Continuar assim mesmo") {
                app.finishCoach()
            }
            .buttonStyle(CapsuleButtonStyle(prominent: app.coach.isReady))
            .keyboardShortcut(.return, modifiers: [])
            .help("Fecha a preparação e mostra o roteiro")
        }
    }
}

/// A orientação do momento, em destaque.
private struct AdviceCard: View {
    let report: CoachReport

    private var color: Color { report.isReady ? Theme.good : Theme.warn }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: report.isReady ? "checkmark.circle.fill" : "arrow.right.circle.fill")
                .font(.system(size: 19))
                .foregroundStyle(color)
            Text(report.headline)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.96))
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(13)
        // Altura mínima fixa para a lista de baixo não pular a cada mensagem.
        .frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous).fill(color.opacity(0.13))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .strokeBorder(color.opacity(0.45), lineWidth: 1)
        )
        .animation(.easeOut(duration: 0.18), value: report.isReady)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Orientação")
        .accessibilityValue(report.headline)
    }
}

/// Uma linha da lista de pontos conferidos.
private struct CoachCheckRow: View {
    let check: CoachCheck
    let isCurrent: Bool
    let detail: String?

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: symbolName)
                .font(.system(size: 15))
                .foregroundStyle(color)
                .frame(width: 18)
            Text(check.topic.title)
                .font(.system(size: 13.5, weight: isCurrent ? .semibold : .regular))
                .foregroundStyle(Color.white.opacity(isCurrent ? 1 : 0.8))
            Spacer(minLength: 6)
            Text(detail ?? statusText)
                .font(.system(size: 11.5))
                .monospacedDigit()
                .foregroundStyle(Theme.textTertiary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(check.topic.title)
        .accessibilityValue(check.state.advice ?? statusText)
    }

    private var symbolName: String {
        switch check.state {
        case .ok: "checkmark.circle.fill"
        case .fix: "exclamationmark.circle.fill"
        case .waiting: "circle.dotted"
        }
    }

    private var color: Color {
        switch check.state {
        case .ok: Theme.good
        case .fix: Theme.warn
        case .waiting: Theme.textTertiary
        }
    }

    private var statusText: String {
        switch check.state {
        case .ok: "ok"
        case .fix: "ajustar"
        case .waiting: "aguardando"
        }
    }
}
