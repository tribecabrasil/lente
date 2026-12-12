import AppKit

/// Uma linha pronta para o teleprompter.
struct PrompterLine: Identifiable, Equatable {
    let id: Int
    let text: String
    /// Espaço extra antes da linha, em frações da altura de uma linha.
    let gapBefore: CGFloat
}

/// Mede palavras na fonte do teleprompter.
protocol WordMeasuring {
    var spaceWidth: CGFloat { get }
    func width(of word: String) -> CGFloat
}

/// Distribui o roteiro em linhas para a largura disponível.
///
/// Vale para qualquer texto colado: as quebras de quem escreveu viram só
/// sugestões, cada frase começa numa linha nova e as linhas são equilibradas
/// e quebradas em pontos naturais. É refeito sempre que o texto, a largura
/// da janela ou o tamanho da letra mudam.
enum PrompterLayout {
    /// Folga para diferenças mínimas entre a medição e o desenho da fonte.
    static let safetyMargin: CGFloat = 0.97

    static func lines(for text: String, maxWidth: CGFloat, measurer: WordMeasuring) -> [PrompterLine] {
        let breaker = LineBreaker(maxWidth: maxWidth * safetyMargin, spaceWidth: measurer.spaceWidth)
        var result: [PrompterLine] = []

        for sentence in ScriptParser.sentences(from: text) {
            let words = sentence.words
            let ranges = breaker.lines(widths: words.map { measurer.width(of: $0.text) }) { index in
                BreakRules.cost(after: index, in: words)
            }
            for (position, range) in ranges.enumerated() {
                result.append(PrompterLine(
                    id: result.count,
                    text: words[range].map(\.text).joined(separator: " "),
                    gapBefore: position == 0 ? gap(sentence.gapBefore) : 0
                ))
            }
        }
        return result
    }

    /// Espaços pequenos, para o próximo trecho estar sempre à vista.
    static func gap(_ gap: ScriptGap) -> CGFloat {
        switch gap {
        case .none: 0
        case .sentence: 0.22
        case .paragraph: 0.55
        case .section: 1.0
        }
    }
}

/// Mede com a fonte do sistema, a mesma usada na tela. Guarda as medidas já feitas.
final class FontWordMeasurer: WordMeasuring {
    let spaceWidth: CGFloat
    private let attributes: [NSAttributedString.Key: Any]
    private var cache: [String: CGFloat] = [:]

    init(fontSize: CGFloat, weight: NSFont.Weight = .semibold) {
        attributes = [.font: NSFont.systemFont(ofSize: fontSize, weight: weight)]
        spaceWidth = NSAttributedString(string: " ", attributes: attributes).size().width
    }

    func width(of word: String) -> CGFloat {
        if let known = cache[word] { return known }
        let measured = NSAttributedString(string: word, attributes: attributes).size().width
        cache[word] = measured
        return measured
    }
}

/// Guarda a última distribuição feita, para não refazer a cada redesenho da tela.
final class PrompterLayoutCache {
    private struct Key: Equatable {
        let text: String
        let width: CGFloat
        let fontSize: CGFloat
    }

    private var key: Key?
    private var lines: [PrompterLine] = []
    private var measurer: FontWordMeasurer?
    private var measurerFontSize: CGFloat = 0

    func lines(for text: String, width: CGFloat, fontSize: CGFloat) -> [PrompterLine] {
        let wanted = Key(text: text, width: width.rounded(), fontSize: fontSize)
        if wanted == key { return lines }

        if measurer == nil || measurerFontSize != fontSize {
            measurer = FontWordMeasurer(fontSize: fontSize)
            measurerFontSize = fontSize
        }
        guard let measurer, wanted.width > 0 else { return [] }
        lines = PrompterLayout.lines(for: text, maxWidth: wanted.width, measurer: measurer)
        key = wanted
        return lines
    }
}
