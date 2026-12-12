import CoreGraphics

/// Divide uma frase em linhas equilibradas.
///
/// Em vez de encher cada linha até não caber mais (o que deixa uma palavra
/// sozinha na última), escolhe o conjunto de quebras de menor custo total,
/// somando duas coisas: o quanto cada linha foge da largura ideal e o quanto
/// cada quebra é ruim para a leitura (`breakCost`).
struct LineBreaker {
    /// Largura máxima de uma linha, em pontos.
    var maxWidth: CGFloat
    /// Largura de um espaço entre palavras.
    var spaceWidth: CGFloat

    /// Peso do desequilíbrio entre linhas, na mesma escala de `BreakRules.Cost`.
    var raggednessWeight = 120.0
    /// Custo fixo por linha: entre soluções parecidas, vence a de menos linhas.
    var lineCost = 3.0
    /// Penalidade para uma palavra sozinha numa linha.
    var orphanCost = 45.0
    /// Penalidade para uma última linha muito curta.
    var widowCost = 25.0

    /// - Parameters:
    ///   - widths: largura de cada palavra, em pontos.
    ///   - breakCost: custo de quebrar depois da palavra de índice dado.
    /// - Returns: os intervalos de palavras de cada linha, em ordem.
    func lines(widths: [CGFloat], breakCost: (Int) -> Double) -> [Range<Int>] {
        let count = widths.count
        guard count > 0 else { return [] }
        guard count > 1, maxWidth > 0 else { return [0..<count] }

        // Somas acumuladas, para medir qualquer trecho em tempo constante.
        var prefix = [CGFloat](repeating: 0, count: count + 1)
        for index in 0..<count { prefix[index + 1] = prefix[index] + widths[index] }
        func width(_ start: Int, _ end: Int) -> CGFloat {
            prefix[end] - prefix[start] + CGFloat(end - start - 1) * spaceWidth
        }

        let total = width(0, count)
        let ideal = min(maxWidth, total / CGFloat(minimumLineCount(widths)))

        var best = [Double](repeating: .infinity, count: count + 1)
        var previous = [Int](repeating: 0, count: count + 1)
        best[0] = 0

        for end in 1...count {
            for start in stride(from: end - 1, through: 0, by: -1) {
                let lineWidth = width(start, end)
                // Uma palavra maior que a linha ainda precisa de uma linha só dela.
                if lineWidth > maxWidth, end - start > 1 { break }
                guard best[start].isFinite else { continue }

                let isLast = end == count
                var cost = best[start] + lineCost + raggedness(lineWidth, ideal: ideal, isLast: isLast)
                if !isLast { cost += breakCost(end - 1) }
                if end - start == 1 { cost += orphanCost }
                if isLast, lineWidth < ideal * 0.33 { cost += widowCost }

                if cost < best[end] {
                    best[end] = cost
                    previous[end] = start
                }
            }
        }

        var ranges: [Range<Int>] = []
        var end = count
        while end > 0 {
            let start = previous[end]
            ranges.append(start..<end)
            end = start
        }
        return ranges.reversed()
    }

    /// Quantas linhas a frase ocupa enchendo cada uma ao máximo.
    private func minimumLineCount(_ widths: [CGFloat]) -> Int {
        var lines = 1
        var used: CGFloat = 0
        for wordWidth in widths {
            let needed = used == 0 ? wordWidth : used + spaceWidth + wordWidth
            if needed > maxWidth, used > 0 {
                lines += 1
                used = wordWidth
            } else {
                used = needed
            }
        }
        return lines
    }

    /// Quanto a linha foge da largura ideal. A última pode ser mais curta sem tanto custo.
    private func raggedness(_ lineWidth: CGFloat, ideal: CGFloat, isLast: Bool) -> Double {
        let deviation = Double((lineWidth - ideal) / maxWidth)
        let weight = isLast && lineWidth < ideal ? raggednessWeight / 2 : raggednessWeight
        return deviation * deviation * weight
    }
}
