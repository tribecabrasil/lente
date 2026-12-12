import Foundation

/// Uma palavra do roteiro, como foi digitada (com a pontuação colada).
struct ScriptWord: Equatable {
    var text: String
    /// Quem escreveu o roteiro quebrou a linha logo depois desta palavra.
    /// Não é uma quebra obrigatória: é só um bom lugar para quebrar, se couber.
    var endsAuthorLine = false
}

/// Quanto espaço separa uma frase da anterior no teleprompter.
enum ScriptGap: Equatable {
    /// Primeira frase do roteiro.
    case none
    /// Frase seguinte no mesmo parágrafo.
    case sentence
    /// Uma linha em branco no texto original.
    case paragraph
    /// Duas ou mais linhas em branco: mudança de assunto.
    case section
}

struct ScriptSentence: Equatable {
    var words: [ScriptWord]
    var gapBefore: ScriptGap

    var text: String { words.map(\.text).joined(separator: " ") }
}

/// Lê o texto cru e o organiza em frases. As quebras de linha de quem
/// escreveu deixam de mandar na tela: a distribuição é feita depois, de
/// acordo com a largura disponível.
enum ScriptParser {
    static func sentences(from raw: String) -> [ScriptSentence] {
        var sentences: [ScriptSentence] = []
        var current: [ScriptWord] = []
        var blankLines = 0
        var gapForNext: ScriptGap = .none

        func close() {
            guard !current.isEmpty else { return }
            sentences.append(ScriptSentence(words: current, gapBefore: gapForNext))
            current = []
            gapForNext = .sentence
        }

        let lines = raw
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .split(separator: "\n", omittingEmptySubsequences: false)

        for line in lines {
            let tokens = line.split(whereSeparator: { $0.isWhitespace })
            guard !tokens.isEmpty else {
                // Linha em branco também encerra a frase (títulos, frases sem ponto final).
                close()
                blankLines += 1
                continue
            }
            if blankLines > 0, !sentences.isEmpty {
                gapForNext = blankLines >= 2 ? .section : .paragraph
            }
            blankLines = 0

            for (index, token) in tokens.enumerated() {
                let text = String(token)
                current.append(ScriptWord(text: text, endsAuthorLine: index == tokens.count - 1))
                if endsSentence(text) { close() }
            }
        }
        close()
        return sentences
    }

    /// Verdadeiro para palavras que fecham uma frase: "dias.", "funciona?", "seu!".
    static func endsSentence(_ token: String) -> Bool {
        let closers = CharacterSet(charactersIn: "\"”’')]»")
        let trimmed = token.trimmingCharacters(in: closers)
        guard let last = trimmed.last, ".!?…".contains(last) else { return false }
        guard last == "." else { return true }

        // Ponto que não fecha frase: abreviações, iniciais e numeração ("1.").
        let body = trimmed.dropLast().lowercased()
        if abbreviations.contains(body) { return false }
        if body.count == 1, body.first?.isLetter == true { return false }
        if !body.isEmpty, body.allSatisfy(\.isNumber) { return false }
        return true
    }

    private static let abbreviations: Set<String> = [
        "sr", "sra", "srs", "sras", "dr", "dra", "drs", "dras", "prof", "profa",
        "ex", "obs", "pág", "pag", "nº", "n", "av", "tel", "ltda", "cia", "vs",
    ]
}
