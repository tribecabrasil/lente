import SwiftUI

/// Editor do roteiro: colar, abrir um arquivo de texto ou digitar.
struct ScriptEditorView: View {
    @Environment(AppState.self) private var app

    var body: some View {
        @Bindable var script = app.script

        VStack(spacing: 0) {
            TextEditor(text: $script.text)
                .font(.system(size: 17))
                .lineSpacing(6)
                .foregroundStyle(Color.white.opacity(0.94))
                .scrollContentBackground(.hidden)
                .padding(.horizontal, 30)
                .padding(.top, 8)
                .overlay(alignment: .topLeading) {
                    if script.text.isEmpty { placeholder }
                }
                .accessibilityLabel("Roteiro")

            footer
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var placeholder: some View {
        Text("Cole ou digite o seu roteiro aqui.")
            .font(.system(size: 17))
            .foregroundStyle(Theme.textTertiary)
            .padding(.horizontal, 35)
            .padding(.top, 8)
            .allowsHitTesting(false)
    }

    private var footer: some View {
        HStack(spacing: 8) {
            Button("Abrir arquivo…") { app.importScript() }
                .buttonStyle(CapsuleButtonStyle())
            Button("Colar") { app.script.pasteFromClipboard() }
                .buttonStyle(CapsuleButtonStyle())
                .help("Substitui o roteiro pelo texto copiado")
            Button("Limpar") { app.script.clear() }
                .buttonStyle(CapsuleButtonStyle())
                .disabled(app.script.text.isEmpty)
                .opacity(app.script.text.isEmpty ? 0.4 : 1)

            Spacer(minLength: 8)

            Text(summary)
                .font(.system(size: 12))
                .foregroundStyle(Theme.textSecondary)
                .monospacedDigit()
                .lineLimit(1)

            Button("Concluir") { app.toggleEditing() }
                .buttonStyle(CapsuleButtonStyle(prominent: true))
                .help("Fechar o editor e voltar ao teleprompter (⌘E)")
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
        .overlay(alignment: .top) {
            Rectangle().fill(Theme.hairline).frame(height: 1)
        }
    }

    /// "175 palavras · cerca de 1 min 15 s"
    private var summary: String {
        let words = app.script.wordCount
        guard words > 0 else { return "Roteiro vazio" }
        let duration = app.script.estimatedDuration(wordsPerMinute: app.scroller.wordsPerMinute)
        let label = words == 1 ? "palavra" : "palavras"
        return "\(words) \(label) · cerca de \(TimeFormatting.spoken(duration))"
    }
}
