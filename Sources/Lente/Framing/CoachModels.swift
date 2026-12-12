import CoreGraphics

/// Medidas de um quadro usadas na preparação: onde o rosto está, como a
/// cabeça está virada e como está a luz.
struct FaceSample: Equatable {
    /// Rosto no espaço do recorte vertical (0...1, origem em cima à esquerda).
    var rect: CGRect
    /// Ângulos da cabeça em graus; `nil` quando a Vision não informa.
    /// `roll`: cabeça tombada para o lado. `yaw`: rosto virado para o lado.
    /// `pitch`: positivo com o rosto voltado para baixo; negativo quando a
    /// câmera vê o rosto de baixo para cima.
    var roll: Double?
    var yaw: Double?
    var pitch: Double?
    var light: LightReading?
}

/// Brilho medido no quadro, de 0 (preto) a 1 (branco).
struct LightReading: Equatable {
    /// Brilho médio do rosto.
    var face: Double
    /// Brilho médio do fundo, acima da linha do queixo.
    var background: Double
    /// Diferença de brilho entre as duas metades do rosto.
    var sideDifference: Double
}

/// Os pontos que a preparação confere, na ordem em que vale a pena corrigir.
enum CoachTopic: String, CaseIterable, Identifiable {
    case angle
    case distance
    case position
    case head
    case light

    var id: String { rawValue }

    var title: String {
        switch self {
        case .angle: "Ângulo da câmera"
        case .distance: "Distância"
        case .position: "Posição no quadro"
        case .head: "Cabeça reta"
        case .light: "Luz no rosto"
        }
    }
}

enum CoachState: Equatable {
    /// Ainda não dá para avaliar (por exemplo, sem rosto no quadro).
    case waiting
    case ok
    /// Precisa de ajuste; o texto diz o que fazer.
    case fix(String)

    var isOK: Bool { self == .ok }

    var advice: String? {
        if case .fix(let text) = self { return text }
        return nil
    }
}

struct CoachCheck: Equatable, Identifiable {
    let topic: CoachTopic
    var state: CoachState

    var id: CoachTopic { topic }
}

/// Resultado da preparação em um instante.
struct CoachReport: Equatable {
    var checks: [CoachCheck]
    var hasFace: Bool
    /// Abertura da tela do Mac em graus (90 = reta), quando o sensor existe.
    var screenAngle: Int?

    static let waiting = CoachReport(
        checks: CoachTopic.allCases.map { CoachCheck(topic: $0, state: .waiting) },
        hasFace: false,
        screenAngle: nil
    )

    /// Tudo conferido e aprovado.
    var isReady: Bool {
        checks.allSatisfy { $0.state.isOK }
    }

    /// O primeiro ponto que precisa de ajuste.
    var pending: CoachCheck? {
        checks.first { $0.state.advice != nil }
    }

    func state(of topic: CoachTopic) -> CoachState {
        checks.first { $0.topic == topic }?.state ?? .waiting
    }

    /// A orientação principal: uma coisa de cada vez.
    var headline: String {
        guard hasFace else {
            // Sem rosto no quadro, só a inclinação da tela pode ser avaliada.
            return state(of: .angle).advice
                ?? "Não encontrei o seu rosto. Sente-se de frente para a câmera."
        }
        if let advice = pending?.state.advice { return advice }
        return isReady ? "Tudo certo. Você está bem enquadrado." : "Conferindo…"
    }
}
