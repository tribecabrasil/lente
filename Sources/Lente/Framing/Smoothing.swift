import CoreGraphics

/// Só troca de valor depois que o novo valor se repete em leituras seguidas.
/// Serve para estados que não podem piscar na tela.
struct Stabilizer<Value: Equatable> {
    private(set) var current: Value
    private var candidate: Value?
    private var streak = 0

    init(initial: Value) {
        current = initial
    }

    /// - Parameter confirmations: quantas leituras iguais seguidas tornam o valor oficial.
    mutating func feed(_ value: Value, confirmations: Int) -> Value {
        guard value != current else {
            candidate = nil
            streak = 0
            return current
        }
        if value == candidate {
            streak += 1
        } else {
            candidate = value
            streak = 1
        }
        if streak >= max(1, confirmations) {
            current = value
            candidate = nil
            streak = 0
        }
        return current
    }

    mutating func reset(to value: Value) {
        current = value
        candidate = nil
        streak = 0
    }
}

/// Média móvel exponencial de um número que pode faltar em algumas leituras.
struct ScalarSmoother {
    private(set) var value: Double?
    /// 0 = não se move, 1 = segue cada leitura sem suavizar.
    var responsiveness = 0.35

    mutating func feed(_ reading: Double?) -> Double? {
        guard let reading else { return value }
        guard let previous = value else {
            value = reading
            return reading
        }
        let blended = previous + (reading - previous) * responsiveness
        value = blended
        return blended
    }

    mutating func reset() {
        value = nil
    }
}

/// Suaviza a posição do rosto para o desenho não tremer.
struct FaceSmoother {
    private(set) var value: CGRect?
    /// 0 = não se move, 1 = segue cada leitura sem suavizar.
    var responsiveness: CGFloat = 0.5

    mutating func feed(_ face: CGRect?) -> CGRect? {
        guard let face else { return value }
        guard let previous = value else {
            value = face
            return face
        }
        let t = responsiveness
        let blended = CGRect(
            x: previous.minX + (face.minX - previous.minX) * t,
            y: previous.minY + (face.minY - previous.minY) * t,
            width: previous.width + (face.width - previous.width) * t,
            height: previous.height + (face.height - previous.height) * t
        )
        value = blended
        return blended
    }

    mutating func reset() {
        value = nil
    }
}

/// Suaviza todas as medidas de um rosto (posição, ângulos e luz) de uma vez.
struct FaceSampleSmoother {
    private var rect = FaceSmoother()
    private var roll = ScalarSmoother()
    private var yaw = ScalarSmoother()
    private var pitch = ScalarSmoother()
    private var faceLight = ScalarSmoother()
    private var backgroundLight = ScalarSmoother()
    private var sideDifference = ScalarSmoother()

    /// A última amostra suavizada, mantida quando o rosto some por um instante.
    private(set) var current: FaceSample?

    mutating func feed(_ sample: FaceSample?) -> FaceSample? {
        guard let sample, let smoothedRect = rect.feed(sample.rect) else { return current }
        var light: LightReading?
        if let reading = sample.light,
           let face = faceLight.feed(reading.face),
           let background = backgroundLight.feed(reading.background),
           let side = sideDifference.feed(reading.sideDifference) {
            light = LightReading(face: face, background: background, sideDifference: side)
        }
        let smoothed = FaceSample(
            rect: smoothedRect,
            roll: roll.feed(sample.roll),
            yaw: yaw.feed(sample.yaw),
            pitch: pitch.feed(sample.pitch),
            light: light
        )
        current = smoothed
        return smoothed
    }

    mutating func reset() {
        self = FaceSampleSmoother()
    }
}
