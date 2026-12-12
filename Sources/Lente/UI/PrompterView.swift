import SwiftUI

/// O teleprompter: o roteiro sobe devagar e a linha a ser lida fica perto do
/// topo da janela, o mais próximo possível da lente.
///
/// O texto nunca é mostrado como foi digitado: `PrompterLayout` o redistribui
/// em linhas cheias e equilibradas para a largura atual, automaticamente.
struct PrompterView: View {
    @Environment(AppState.self) private var app
    @State private var layoutCache = PrompterLayoutCache()

    /// Altura da linha de leitura, como fração da área do teleprompter.
    private let readLineFraction: CGFloat = 0.20
    private let maxColumnWidth: CGFloat = 680
    private let sidePadding: CGFloat = 30

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let readLine = max(36, size.height * readLineFraction)
            let columnWidth = min(maxColumnWidth, max(120, size.width - sidePadding * 2))
            let lines = layoutCache.lines(
                for: app.script.text, width: columnWidth, fontSize: app.scroller.fontSize
            )

            ZStack(alignment: .top) {
                if lines.isEmpty {
                    emptyState
                } else {
                    scrollingText(lines, width: columnWidth, readLine: readLine)
                        .frame(width: size.width, height: size.height, alignment: .top)
                        .mask(fadeMask(readLine: readLine, height: size.height))
                    ReadLineMarkers(color: markerColor)
                        .offset(y: readLine - 8)
                }
            }
            .frame(width: size.width, height: size.height, alignment: .top)
            .overlay(
                ScrollWheelCatcher { delta in
                    app.scroller.nudge(byPoints: -delta)
                }
            )
        }
        .clipped()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Teleprompter")
        .accessibilityValue(app.script.text)
    }

    private var markerColor: Color {
        app.isCameraLive ? Theme.color(for: app.framing.status) : Theme.textTertiary
    }

    /// O texto inteiro, deslocado para cima conforme o progresso da rolagem.
    private func scrollingText(_ lines: [PrompterLine], width: CGFloat, readLine: CGFloat) -> some View {
        let scroller = app.scroller
        return TimelineView(.animation(paused: !scroller.isRunning)) { timeline in
            ScriptLinesView(lines: lines, fontSize: scroller.fontSize, width: width)
                .equatable()
                .onGeometryChange(for: CGFloat.self) { proxy in
                    proxy.size.height
                } action: { height in
                    scroller.contentHeight = height
                }
                .offset(y: readLine - scroller.offset(at: timeline.date))
        }
    }

    /// Texto já lido some no topo; o que vem depois continua legível até
    /// quase o fim da área, para a pessoa ver para onde a frase vai.
    private func fadeMask(readLine: CGFloat, height: CGFloat) -> some View {
        let lineHeight = app.scroller.fontSize * ScriptLinesView.lineHeightFactor
        let solidStart = max(0.02, (readLine - lineHeight * 1.2) / max(height, 1))
        return LinearGradient(
            stops: [
                .init(color: .clear, location: 0),
                .init(color: .black, location: min(solidStart, 0.5)),
                .init(color: .black, location: 0.74),
                .init(color: .black.opacity(0.18), location: 1),
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "text.alignleft")
                .font(.system(size: 30, weight: .light))
                .foregroundStyle(Theme.textTertiary)
            Text("Sem roteiro")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.9))
            Text("Clique no lápis, no canto de cima, para colar ou abrir o seu texto.\nVocê também pode gravar sem roteiro.")
                .font(.system(size: 13))
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// As linhas do roteiro, já distribuídas. Cada linha é desenhada inteira, sem
/// nova quebra. É `Equatable` para o SwiftUI não refazer todas as linhas a
/// cada quadro da rolagem: nesse momento só o deslocamento muda.
private struct ScriptLinesView: View, Equatable {
    /// Altura de uma linha (letra mais entrelinha), em múltiplos do tamanho da letra.
    static let lineHeightFactor: CGFloat = 1.5

    let lines: [PrompterLine]
    let fontSize: CGFloat
    let width: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: fontSize * 0.30) {
            ForEach(lines) { line in
                Text(line.text)
                    .lineLimit(1)
                    // Rede de segurança: uma palavra maior que a coluna encolhe em vez de cortar.
                    .minimumScaleFactor(0.6)
                    .padding(.top, line.gapBefore * fontSize * Self.lineHeightFactor)
            }
        }
        .font(.system(size: fontSize, weight: .semibold))
        .foregroundStyle(Color.white)
        .frame(width: width, alignment: .leading)
        // O texto ocupa a altura que precisa, mesmo sendo maior que a janela;
        // sem isso as linhas seriam espremidas (e encolhidas) para caber.
        .fixedSize(horizontal: false, vertical: true)
    }
}
