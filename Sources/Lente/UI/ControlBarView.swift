import SwiftUI

/// Barra de baixo: ajustes do teleprompter, botão de gravar e transporte.
struct ControlBarView: View {
    var body: some View {
        ZStack {
            RecordControl()
            HStack(alignment: .center) {
                PrompterSettings()
                Spacer(minLength: 0)
                PrompterTransport()
            }
        }
        .padding(.horizontal, 18)
        .frame(height: 104)
        .background(Theme.panel)
        .overlay(alignment: .top) {
            Rectangle().fill(Theme.hairline).frame(height: 1)
        }
    }
}

// MARK: - Gravar

private struct RecordControl: View {
    @Environment(AppState.self) private var app

    var body: some View {
        VStack(spacing: 6) {
            Button {
                app.toggleRecording()
            } label: {
                RecordGlyph(isRecording: app.isRecording)
            }
            .buttonStyle(.plain)
            .disabled(!app.canToggleRecording)
            .opacity(app.canToggleRecording ? 1 : 0.35)
            .help(helpText)
            .accessibilityLabel(app.isRecording ? "Parar gravação" : "Gravar")

            statusLine
                .font(.system(size: 12, weight: .medium))
                .monospacedDigit()
                .frame(height: 15)
        }
    }

    @ViewBuilder
    private var statusLine: some View {
        switch app.phase {
        case .recording(let since):
            TimelineView(.periodic(from: since, by: 0.5)) { timeline in
                Text(TimeFormatting.clock(timeline.date.timeIntervalSince(since)))
            }
            .foregroundStyle(Theme.record)
        case .countdown:
            Text("Toque para cancelar").foregroundStyle(Theme.textSecondary)
        case .saving:
            Text("Salvando…").foregroundStyle(Theme.textSecondary)
        default:
            Text("Gravar  ⌘R").foregroundStyle(Theme.textSecondary)
        }
    }

    private var helpText: String {
        switch app.phase {
        case .recording: "Parar e salvar a gravação (⌘R)"
        case .countdown: "Cancelar a contagem"
        default: "Gravar: contagem de 3 segundos e o roteiro começa a rolar (⌘R)"
        }
    }
}

/// Botão vermelho: círculo quando parado, quadrado quando gravando.
private struct RecordGlyph: View {
    let isRecording: Bool

    var body: some View {
        ZStack {
            Circle()
                .strokeBorder(Color.white.opacity(0.88), lineWidth: 3)
                .frame(width: 56, height: 56)
            RoundedRectangle(cornerRadius: isRecording ? 6 : 22, style: .continuous)
                .fill(Theme.record)
                .frame(width: isRecording ? 22 : 44, height: isRecording ? 22 : 44)
        }
        .contentShape(Circle())
        .animation(.spring(duration: 0.25), value: isRecording)
    }
}

// MARK: - Ajustes do teleprompter

private struct PrompterSettings: View {
    @Environment(AppState.self) private var app

    var body: some View {
        let scroller = app.scroller
        VStack(alignment: .leading, spacing: 8) {
            StepperRow(
                title: "Velocidade",
                value: "\(Int(scroller.wordsPerMinute)) ppm",
                help: "Palavras por minuto: quanto maior, mais rápido o texto sobe",
                onMinus: { scroller.stepSpeed(by: -10) },
                onPlus: { scroller.stepSpeed(by: 10) }
            )
            StepperRow(
                title: "Texto",
                value: "\(Int(scroller.fontSize)) pt",
                help: "Tamanho da letra do roteiro",
                onMinus: { scroller.stepFont(by: -2) },
                onPlus: { scroller.stepFont(by: 2) }
            )
        }
    }
}

private struct StepperRow: View {
    let title: String
    let value: String
    let help: String
    let onMinus: () -> Void
    let onPlus: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            Text(title)
                .font(.system(size: 11.5))
                .foregroundStyle(Theme.textSecondary)
                .frame(width: 66, alignment: .leading)
            Button(action: onMinus) { Image(systemName: "minus") }
                .buttonStyle(IconButtonStyle(size: 22))
                .accessibilityLabel("Diminuir \(title.lowercased())")
            Text(value)
                .font(.system(size: 12, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(Color.white.opacity(0.92))
                .frame(width: 60)
            Button(action: onPlus) { Image(systemName: "plus") }
                .buttonStyle(IconButtonStyle(size: 22))
                .accessibilityLabel("Aumentar \(title.lowercased())")
        }
        .help(help)
    }
}

// MARK: - Transporte do teleprompter

private struct PrompterTransport: View {
    @Environment(AppState.self) private var app

    var body: some View {
        let isDisabled = app.isEditingScript || app.script.isEmpty
        HStack(spacing: 10) {
            Button {
                app.rewindPrompter()
            } label: {
                Image(systemName: "backward.end.fill")
            }
            .buttonStyle(IconButtonStyle(size: 34))
            .help("Voltar o roteiro ao início (⌘↩)")
            .accessibilityLabel("Voltar ao início")

            Button {
                app.togglePrompter()
            } label: {
                Image(systemName: app.scroller.isRunning ? "pause.fill" : "play.fill")
            }
            .buttonStyle(IconButtonStyle(size: 34))
            .help("Rolar ou pausar o roteiro (barra de espaço)")
            .accessibilityLabel(app.scroller.isRunning ? "Pausar rolagem" : "Rolar roteiro")
        }
        .disabled(isDisabled)
    }
}
