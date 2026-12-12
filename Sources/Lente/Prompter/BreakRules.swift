import Foundation

/// Diz o quanto é ruim quebrar a linha em cada ponto de uma frase.
///
/// A ideia é a de quem prepara um texto para ser lido em voz alta: a linha
/// termina onde a voz faria uma pausa natural, e nunca deixa pendurada uma
/// palavra que só faz sentido com a seguinte ("de", "que", "não", "por").
/// As listas são de português.
enum BreakRules {
    /// Custo de quebrar entre `words[index]` e `words[index + 1]`. Menor é melhor.
    static func cost(after index: Int, in words: [ScriptWord]) -> Double {
        guard index >= 0, index + 1 < words.count else { return 0 }
        let current = words[index]
        let currentKey = key(current.text)
        let nextKey = key(words[index + 1].text)
        let afterNextKey = index + 2 < words.count ? key(words[index + 2].text) : ""

        // Pontuação: a pausa já existe na fala.
        if let last = current.text.last {
            if ":;".contains(last) { return Cost.strongPunctuation }
            if ",—–".contains(last) { return Cost.comma }
        }

        // Palavra pendurada no fim da linha: o pior caso.
        if dangling.contains(currentKey) { return Cost.dangling }

        // Números não se separam: "vinte e oito", "setenta a oitenta", "oitenta por cento".
        if isNumber(currentKey) {
            if isNumber(nextKey) { return Cost.insideNumber }
            if numberJoiners.contains(nextKey), isNumber(afterNextKey) { return Cost.insideNumber }
            if nextKey == "por", afterNextKey == "cento" { return Cost.beforeUnit }
            // Número e o que ele conta: "mil leads", "28 dias".
            return Cost.numberAndNoun
        }

        // Quem escreveu quebrou aqui: bom sinal de onde a frase respira.
        if current.endsAuthorLine { return Cost.authorLine }

        if conjunctions.contains(nextKey) { return Cost.beforeConjunction }
        if prepositions.contains(nextKey) { return Cost.beforePreposition }
        return Cost.neutral
    }

    /// Palavra em minúsculas, sem a pontuação das pontas.
    static func key(_ word: String) -> String {
        word.trimmingCharacters(in: CharacterSet.alphanumerics.inverted).lowercased()
    }

    static func isNumber(_ key: String) -> Bool {
        guard !key.isEmpty else { return false }
        if numberWords.contains(key) { return true }
        return key.contains(where: \.isNumber) && key.allSatisfy { $0.isNumber || ".,".contains($0) }
    }

    /// Verdadeiro se a palavra não deve terminar uma linha.
    static func isDangling(_ word: String) -> Bool {
        guard let last = word.last, !".!?…:;,".contains(last) else { return false }
        return dangling.contains(key(word))
    }

    enum Cost {
        static let strongPunctuation = 0.0
        static let authorLine = 2.0
        static let comma = 3.0
        static let beforeConjunction = 8.0
        static let beforePreposition = 12.0
        static let neutral = 24.0
        static let numberAndNoun = 40.0
        static let beforeUnit = 60.0
        static let insideNumber = 90.0
        /// Tão caro que só acontece quando não existe outra quebra possível.
        static let dangling = 300.0
    }

    // MARK: - Listas

    private static let numberJoiners: Set<String> = ["e", "a"]

    /// Palavras que pedem a seguinte: artigos, preposições, conjunções,
    /// possessivos, demonstrativos e alguns verbos e advérbios curtos.
    private static let dangling: Set<String> = [
        "o", "a", "os", "as", "um", "uma", "uns", "umas",
        "de", "do", "da", "dos", "das", "dum", "duma", "em", "no", "na", "nos", "nas", "num", "numa",
        "por", "pelo", "pela", "pelos", "pelas", "para", "pra", "pro", "pros", "pras",
        "com", "sem", "sob", "sobre", "até", "entre", "ao", "aos", "à", "às", "desde", "contra", "após",
        "e", "ou", "mas", "que", "se", "porque", "pois", "como", "quando", "nem", "porém",
        "meu", "minha", "meus", "minhas", "seu", "sua", "seus", "suas",
        "nosso", "nossa", "nossos", "nossas",
        "este", "esta", "estes", "estas", "esse", "essa", "esses", "essas", "aquele", "aquela",
        "cada", "todo", "toda", "todos", "todas", "qualquer",
        "não", "só", "muito", "mais", "menos", "tão",
        "é", "são", "foi", "era", "ser", "está", "estão", "tem", "têm", "vai", "vão",
    ]

    /// Antes destas a frase costuma respirar.
    private static let conjunctions: Set<String> = [
        "e", "ou", "mas", "que", "se", "porque", "pois", "como", "quando", "nem", "porém", "então",
        "enquanto", "embora", "para", "pra", "pro", "pros", "pras",
    ]

    /// Antes destas a quebra é aceitável. "de/do/da" ficam de fora: costumam
    /// estar no meio de um nome composto ("agentes de IA").
    private static let prepositions: Set<String> = [
        "em", "no", "na", "nos", "nas", "com", "sem", "por", "pelo", "pela", "sobre", "entre",
        "até", "ao", "aos", "à", "às", "desde",
    ]

    private static let numberWords: Set<String> = [
        "zero", "um", "uma", "dois", "duas", "três", "quatro", "cinco", "seis", "sete", "oito", "nove",
        "dez", "onze", "doze", "treze", "catorze", "quatorze", "quinze", "dezesseis", "dezessete",
        "dezoito", "dezenove", "vinte", "trinta", "quarenta", "cinquenta", "sessenta", "setenta",
        "oitenta", "noventa", "cem", "cento", "duzentos", "trezentos", "quatrocentos", "quinhentos",
        "seiscentos", "setecentos", "oitocentos", "novecentos", "mil", "milhão", "milhões",
        "bilhão", "bilhões",
    ]
}
