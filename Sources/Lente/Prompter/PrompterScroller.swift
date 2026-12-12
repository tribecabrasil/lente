import Foundation
import Observation

/// Controla a rolagem do teleprompter.
///
/// A posição é guardada como progresso (0 = primeira linha na marca de leitura,
/// 1 = fim do texto), não em pontos: assim mudar o tamanho da fonte ou da
/// janela não faz o texto pular. A velocidade vem das palavras por minuto.
@MainActor
@Observable
final class PrompterScroller {
    static let speedRange: ClosedRange<Double> = 80...240
    static let fontRange: ClosedRange<Double> = 22...72

    private(set) var wordsPerMinute: Double
    private(set) var fontSize: Double
    private(set) var isRunning = false

    /// Altura do texto renderizado, informada pela view.
    var contentHeight: CGFloat = 0
    /// Total de palavras do roteiro. Altere só com a rolagem parada.
    var wordCount = 0

    private var baseProgress: Double = 0
    private var startedAt: Date?

    init(
        wordsPerMinute: Double = Preferences.wordsPerMinute,
        fontSize: Double = Preferences.fontSize
    ) {
        self.wordsPerMinute = wordsPerMinute.clamped(to: Self.speedRange)
        self.fontSize = fontSize.clamped(to: Self.fontRange)
    }

    // MARK: - Posição

    /// Tempo para ler o roteiro inteiro na velocidade atual, em segundos.
    var totalDuration: TimeInterval {
        TextMetrics.readingTime(wordCount: wordCount, wordsPerMinute: wordsPerMinute)
    }

    func progress(at date: Date) -> Double {
        guard isRunning, let startedAt, totalDuration > 0 else { return baseProgress }
        let advanced = date.timeIntervalSince(startedAt) / totalDuration
        return (baseProgress + advanced).clamped(to: 0...1)
    }

    /// Quantos pontos o texto já subiu.
    func offset(at date: Date) -> CGFloat {
        CGFloat(progress(at: date)) * contentHeight
    }

    func isFinished(at date: Date = .now) -> Bool {
        progress(at: date) >= 1
    }

    // MARK: - Transporte

    func start(at now: Date = .now) {
        guard !isRunning else { return }
        if baseProgress >= 1 { baseProgress = 0 }
        startedAt = now
        isRunning = true
    }

    func pause(at now: Date = .now) {
        guard isRunning else { return }
        baseProgress = progress(at: now)
        startedAt = nil
        isRunning = false
    }

    /// Alterna rolar/pausar. Se o texto já acabou, volta ao início e rola de novo.
    func toggle(at now: Date = .now) {
        if isRunning, isFinished(at: now) {
            rewind(at: now)
        } else if isRunning {
            pause(at: now)
        } else {
            start(at: now)
        }
    }

    /// Volta à primeira linha. Se estava rolando, continua rolando do início.
    func rewind(at now: Date = .now) {
        baseProgress = 0
        startedAt = isRunning ? now : nil
    }

    /// Ajuste manual (trackpad): positivo avança o texto.
    func nudge(byPoints points: CGFloat, at now: Date = .now) {
        guard contentHeight > 0 else { return }
        rebase(at: now)
        baseProgress = (baseProgress + Double(points / contentHeight)).clamped(to: 0...1)
    }

    // MARK: - Ajustes

    func setSpeed(_ value: Double, at now: Date = .now) {
        // Fixa a posição atual antes de mudar a velocidade, para o texto não pular.
        rebase(at: now)
        wordsPerMinute = value.clamped(to: Self.speedRange)
        Preferences.wordsPerMinute = wordsPerMinute
    }

    func stepSpeed(by delta: Double) {
        setSpeed(wordsPerMinute + delta)
    }

    func setFontSize(_ value: Double) {
        fontSize = value.clamped(to: Self.fontRange)
        Preferences.fontSize = fontSize
    }

    func stepFont(by delta: Double) {
        setFontSize(fontSize + delta)
    }

    private func rebase(at now: Date) {
        baseProgress = progress(at: now)
        if isRunning { startedAt = now }
    }
}
