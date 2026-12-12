import CoreGraphics
import XCTest
@testable import Lente

/// Mede como se toda letra tivesse 10 pontos: larguras fáceis de conferir.
private struct FixedWidthMeasurer: WordMeasuring {
    let spaceWidth: CGFloat = 10
    func width(of word: String) -> CGFloat { CGFloat(word.count) * 10 }
}

private func words(_ sentence: String) -> [ScriptWord] {
    sentence.split(separator: " ").map { ScriptWord(text: String($0)) }
}

/// Largura que comporta `characters` letras, já descontada a margem de segurança.
private func width(forCharacters characters: Int) -> CGFloat {
    (CGFloat(characters) * 10 + 1) / PrompterLayout.safetyMargin
}

private let sampleScript = """
Um cliente meu captou mil leads
nos últimos vinte e oito dias.

De setenta a oitenta por cento, orgânico.
Vindo do Google e do ChatGPT.


E não foi pedindo um texto pra IA
e publicando.

Isso todo mundo faz.
E é por isso que não funciona.


O Google e o ChatGPT têm um objetivo só:
entregar a melhor resposta
pro usuário DELES.

Não pro seu negócio.


Quando eles te recomendam,
estão te emprestando a autoridade deles.

E só fazem isso
com quem realmente ajuda quem está perguntando.
"""

final class ScriptParserTests: XCTestCase {
    func testSplitsSentencesAndClassifiesGaps() {
        let sentences = ScriptParser.sentences(from: sampleScript)
        XCTAssertEqual(sentences[0].text, "Um cliente meu captou mil leads nos últimos vinte e oito dias.")
        XCTAssertEqual(sentences[0].gapBefore, .none)
        XCTAssertEqual(sentences[1].text, "De setenta a oitenta por cento, orgânico.")
        XCTAssertEqual(sentences[1].gapBefore, .paragraph)
        XCTAssertEqual(sentences[2].text, "Vindo do Google e do ChatGPT.")
        XCTAssertEqual(sentences[2].gapBefore, .sentence)
        XCTAssertEqual(sentences[3].text, "E não foi pedindo um texto pra IA e publicando.")
        XCTAssertEqual(sentences[3].gapBefore, .section)
    }

    func testAuthorLineBreaksBecomeHints() {
        let first = ScriptParser.sentences(from: sampleScript)[0].words
        XCTAssertEqual(first.filter(\.endsAuthorLine).map(\.text), ["leads", "dias."])
    }

    func testAbbreviationsAndNumberingDoNotEndSentences() {
        let sentences = ScriptParser.sentences(from: "1. O Dr. Silva chegou. Falou pouco!")
        XCTAssertEqual(sentences.map(\.text), ["1. O Dr. Silva chegou.", "Falou pouco!"])
    }

    func testBlankLineEndsASentenceWithoutPunctuation() {
        let sentences = ScriptParser.sentences(from: "Abertura\n\nUm cliente meu captou mil leads.")
        XCTAssertEqual(sentences.map(\.text), ["Abertura", "Um cliente meu captou mil leads."])
        XCTAssertEqual(sentences[1].gapBefore, .paragraph)
    }

    func testClosingQuoteAfterThePeriodStillEndsTheSentence() {
        let sentences = ScriptParser.sentences(from: "Muita gente me diz: \"é tudo igual.\" É igual quando escreve sozinha.")
        XCTAssertEqual(sentences.count, 2)
    }

    func testEmptyTextHasNoSentences() {
        XCTAssertTrue(ScriptParser.sentences(from: "  \n\n ").isEmpty)
    }
}

final class BreakRulesTests: XCTestCase {
    private func cost(_ sentence: String, after word: String) -> Double {
        let list = words(sentence)
        let index = list.firstIndex { $0.text == word }!
        return BreakRules.cost(after: index, in: list)
    }

    func testNeverLeavesAFunctionWordAtTheEndOfALine() {
        let sentence = "E é por isso que não funciona."
        for word in ["E", "é", "por", "que", "não"] {
            XCTAssertEqual(cost(sentence, after: word), BreakRules.Cost.dangling, word)
        }
    }

    func testPunctuationIsTheBestPlaceToBreak() {
        XCTAssertEqual(cost("têm um objetivo só: entregar a melhor resposta", after: "só:"), 0)
        XCTAssertEqual(cost("Quando eles te recomendam, estão emprestando", after: "recomendam,"), BreakRules.Cost.comma)
    }

    func testNumbersStayTogether() {
        let sentence = "nos últimos vinte e oito dias de setenta a oitenta por cento"
        XCTAssertEqual(cost(sentence, after: "vinte"), BreakRules.Cost.insideNumber)
        XCTAssertEqual(cost(sentence, after: "setenta"), BreakRules.Cost.insideNumber)
        XCTAssertEqual(cost(sentence, after: "oitenta"), BreakRules.Cost.beforeUnit)
        XCTAssertEqual(cost(sentence, after: "oito"), BreakRules.Cost.numberAndNoun)
        XCTAssertEqual(cost("captou 1.000 leads em 28 dias", after: "28"), BreakRules.Cost.numberAndNoun)
    }

    func testBreakingBeforeAConjunctionBeatsANeutralBreak() {
        let beforeConjunction = cost("ajuda os clientes quando eles perguntam", after: "clientes")
        let neutral = cost("ajuda os clientes quando eles perguntam", after: "eles")
        XCTAssertLessThan(beforeConjunction, neutral)
    }

    func testAuthorLineIsAPreferredBreak() {
        var list = words("captou mil leads nos últimos dias")
        list[2].endsAuthorLine = true
        XCTAssertEqual(BreakRules.cost(after: 2, in: list), BreakRules.Cost.authorLine)
    }

    func testDanglingHelperIgnoresWordsFollowedByPunctuation() {
        XCTAssertTrue(BreakRules.isDangling("não"))
        XCTAssertFalse(BreakRules.isDangling("não,"))
        XCTAssertFalse(BreakRules.isDangling("leads"))
    }
}

final class LineBreakerTests: XCTestCase {
    private func lines(_ sentence: String, characters: Int) -> [String] {
        let list = words(sentence)
        let breaker = LineBreaker(maxWidth: CGFloat(characters) * 10 + 1, spaceWidth: 10)
        let ranges = breaker.lines(widths: list.map { CGFloat($0.text.count) * 10 }) { index in
            BreakRules.cost(after: index, in: list)
        }
        return ranges.map { list[$0].map(\.text).joined(separator: " ") }
    }

    func testSentenceThatFitsStaysOnOneLine() {
        XCTAssertEqual(lines("Isso todo mundo faz.", characters: 30), ["Isso todo mundo faz."])
    }

    func testLinesAreBalancedInsteadOfLeavingOneWordAlone() {
        // Enchendo ao máximo ficaria "casa casa casa" + "casa".
        XCTAssertEqual(lines("casa casa casa casa", characters: 14), ["casa casa", "casa casa"])
    }

    func testBreaksWhereTheSentenceBreathes() {
        XCTAssertEqual(
            lines("Um cliente meu captou mil leads nos últimos vinte e oito dias.", characters: 27),
            ["Um cliente meu captou", "mil leads nos últimos", "vinte e oito dias."]
        )
        XCTAssertEqual(
            lines("De setenta a oitenta por cento, orgânico.", characters: 27),
            ["De setenta a oitenta", "por cento, orgânico."]
        )
    }

    func testWordWiderThanTheLineGetsItsOwnLine() {
        let result = lines("um paralelepipedozinho azul", characters: 10)
        XCTAssertTrue(result.contains("paralelepipedozinho"))
        XCTAssertEqual(result.joined(separator: " "), "um paralelepipedozinho azul")
    }

    func testEmptyAndSingleWord() {
        XCTAssertEqual(lines("Sim.", characters: 10), ["Sim."])
        let breaker = LineBreaker(maxWidth: 100, spaceWidth: 10)
        XCTAssertTrue(breaker.lines(widths: []) { _ in 0 }.isEmpty)
    }
}

final class PrompterLayoutTests: XCTestCase {
    private let measurer = FixedWidthMeasurer()

    private func layout(characters: Int) -> [PrompterLine] {
        PrompterLayout.lines(for: sampleScript, maxWidth: width(forCharacters: characters), measurer: measurer)
    }

    /// Em qualquer largura: nada é cortado, nada se perde, nenhuma linha
    /// termina numa palavra pendurada.
    func testInvariantsAcrossWindowWidths() {
        let expectedWords = sampleScript.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        for characters in [22, 27, 33, 40, 55, 80, 120] {
            let lines = layout(characters: characters)
            let produced = lines.flatMap { $0.text.split(separator: " ").map(String.init) }
            XCTAssertEqual(produced, expectedWords, "palavras em \(characters) letras")
            for line in lines {
                XCTAssertLessThanOrEqual(line.text.count, characters, "\"\(line.text)\" em \(characters) letras")
                let lastWord = String(line.text.split(separator: " ").last ?? "")
                XCTAssertFalse(BreakRules.isDangling(lastWord), "\"\(line.text)\" em \(characters) letras")
            }
        }
    }

    /// Coluna estreitíssima (letra enorme): algumas frases só têm quebras
    /// ruins, como "Não pro seu negócio.". Mesmo assim nada se perde nem estoura.
    func testVeryNarrowColumnStillKeepsEveryWordAndFits() {
        let expectedWords = sampleScript.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        let lines = layout(characters: 18)
        XCTAssertEqual(lines.flatMap { $0.text.split(separator: " ").map(String.init) }, expectedWords)
        XCTAssertTrue(lines.allSatisfy { $0.text.count <= 18 })
        // Onde havia saída, a palavra pendurada foi evitada.
        XCTAssertFalse(lines.contains { $0.text == "De setenta a" || $0.text == "emprestando a" })
    }

    func testEverySentenceStartsOnANewLine() {
        let lines = layout(characters: 120)
        let sentences = ScriptParser.sentences(from: sampleScript)
        // Com espaço de sobra, é exatamente uma linha por frase.
        XCTAssertEqual(lines.map(\.text), sentences.map(\.text))
    }

    func testAuthorPhrasingIsKeptWhenItFits() {
        let lines = layout(characters: 40).map(\.text)
        XCTAssertEqual(Array(lines.prefix(2)), [
            "Um cliente meu captou mil leads",
            "nos últimos vinte e oito dias.",
        ])
    }

    func testGapsFollowTheStructureOfTheScript() {
        let lines = layout(characters: 120)
        XCTAssertEqual(lines[0].gapBefore, 0)
        XCTAssertEqual(lines[1].gapBefore, PrompterLayout.gap(.paragraph))
        XCTAssertEqual(lines[2].gapBefore, PrompterLayout.gap(.sentence))
        XCTAssertEqual(lines[3].gapBefore, PrompterLayout.gap(.section))
        XCTAssertLessThan(PrompterLayout.gap(.sentence), PrompterLayout.gap(.paragraph))
        XCTAssertLessThanOrEqual(PrompterLayout.gap(.section), 1, "o maior espaço não passa de uma linha")
    }

    func testOnlyTheFirstLineOfASentenceCarriesTheGap() {
        let lines = layout(characters: 22)
        let second = lines.firstIndex { $0.text.hasPrefix("De setenta") }!
        XCTAssertGreaterThan(lines[second].gapBefore, 0)
        XCTAssertEqual(lines[second + 1].gapBefore, 0)
    }

    func testLineIdsAreSequential() {
        let lines = layout(characters: 27)
        XCTAssertEqual(lines.map(\.id), Array(0..<lines.count))
    }

    func testCacheReturnsTheSameLinesUntilSomethingChanges() {
        let cache = PrompterLayoutCache()
        let first = cache.lines(for: sampleScript, width: 480, fontSize: 30)
        XCTAssertFalse(first.isEmpty)
        XCTAssertEqual(cache.lines(for: sampleScript, width: 480, fontSize: 30), first)
        let narrower = cache.lines(for: sampleScript, width: 300, fontSize: 30)
        XCTAssertGreaterThan(narrower.count, first.count)
        XCTAssertTrue(cache.lines(for: "", width: 480, fontSize: 30).isEmpty)
    }
}
