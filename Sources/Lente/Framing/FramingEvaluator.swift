import CoreGraphics

/// Decide se o rosto está bem enquadrado e, se não, para onde ir.
/// Lógica pura: recebe o retângulo do rosto já no espaço do recorte vertical.
struct FramingEvaluator {
    var rules: FramingRules = .standard

    /// - Parameters:
    ///   - face: rosto normalizado no recorte (origem em cima à esquerda), ou `nil`.
    ///   - wasGood: se a leitura anterior era boa; nesse caso os limites ganham folga.
    func status(for face: CGRect?, wasGood: Bool = false) -> FramingStatus {
        guard let face, face.width > 0, face.height > 0 else { return .searching }
        let slack = wasGood ? rules.hysteresis : 0

        // 1. Distância: rosto grande demais ou pequeno demais.
        if face.height > rules.faceHeightRange.upperBound + slack { return .adjust(.moveBack) }
        if face.height < rules.faceHeightRange.lowerBound - slack { return .adjust(.comeCloser) }

        // 2. Horizontal. A imagem não é espelhada: rosto à esquerda da imagem
        //    significa que a pessoa está deslocada para a própria direita,
        //    então deve ir para a esquerda dela.
        let tolerance = rules.centerXTolerance + slack
        if face.midX < 0.5 - tolerance || face.minX < rules.edgeMargin - slack {
            return .adjust(.moveLeft)
        }
        if face.midX > 0.5 + tolerance || face.maxX > 1 - rules.edgeMargin + slack {
            return .adjust(.moveRight)
        }

        // 3. Vertical, pela linha dos olhos: alta demais corta a cabeça;
        //    baixa demais deixa o rosto no meio do quadro, com teto sobrando.
        let eyeLine = FramingRules.eyeLine(of: face)
        if face.minY < rules.minimumHeadroom - slack || eyeLine < rules.eyeLineRange.lowerBound - slack {
            return .adjust(.moveDown)
        }
        if eyeLine > rules.eyeLineRange.upperBound + slack {
            return .adjust(.moveUp)
        }
        return .good
    }
}

/// Evita que o sinal pisque: um estado novo só vale depois de se repetir
/// em leituras seguidas. Perder o rosto exige mais repetições, porque o
/// detector falha em quadros isolados (piscar de olhos, mão no rosto).
struct FramingStabilizer {
    var confirmations = 2
    var confirmationsToLoseFace = 4

    private var core = Stabilizer<FramingStatus>(initial: .searching)

    var current: FramingStatus { core.current }

    mutating func feed(_ status: FramingStatus) -> FramingStatus {
        let needed = status == .searching ? confirmationsToLoseFace : confirmations
        return core.feed(status, confirmations: needed)
    }

    mutating func reset() {
        core.reset(to: .searching)
    }
}
