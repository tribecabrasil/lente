import CoreGraphics

/// Para onde a pessoa deve ir para entrar no quadro.
/// As direções são sempre do ponto de vista de quem está sendo filmado.
enum FramingHint: Equatable {
    case moveLeft
    case moveRight
    case moveUp
    case moveDown
    case comeCloser
    case moveBack

    var text: String {
        switch self {
        case .moveLeft: "Mais para a sua esquerda"
        case .moveRight: "Mais para a sua direita"
        case .moveUp: "Rosto baixo: suba um pouco"
        case .moveDown: "Rosto alto: desça um pouco"
        case .comeCloser: "Chegue mais perto"
        case .moveBack: "Afaste-se um pouco"
        }
    }
}

enum FramingStatus: Equatable {
    /// Nenhum rosto encontrado no quadro.
    case searching
    /// Há um rosto, mas fora da zona ideal.
    case adjust(FramingHint)
    /// Rosto bem enquadrado.
    case good

    var isGood: Bool { self == .good }

    var text: String {
        switch self {
        case .searching: "Rosto não encontrado"
        case .adjust(let hint): hint.text
        case .good: "Enquadrado"
        }
    }
}

/// O que a interface mostra durante a gravação: o estado e onde o rosto está.
struct FramingReading: Equatable {
    var status: FramingStatus
    /// Rosto em coordenadas normalizadas do recorte vertical
    /// (0...1, origem no canto superior esquerdo). `nil` sem rosto.
    var face: CGRect?

    static let searching = FramingReading(status: .searching, face: nil)

    /// Diferença grande o bastante para valer um novo desenho na tela.
    func differsVisibly(from other: FramingReading?) -> Bool {
        guard let other else { return true }
        if status != other.status { return true }
        switch (face, other.face) {
        case (nil, nil):
            return false
        case let (current?, previous?):
            let threshold: CGFloat = 0.012
            return abs(current.midX - previous.midX) > threshold
                || abs(current.midY - previous.midY) > threshold
                || abs(current.height - previous.height) > threshold
        default:
            return true
        }
    }
}

/// Limites do sinal de enquadramento, em frações do recorte vertical.
/// São mais tolerantes que os da preparação (`CoachRules`): durante a
/// gravação o sinal só deve acender quando a pessoa realmente saiu do lugar.
struct FramingRules: Equatable {
    /// Distância máxima do centro do rosto ao centro horizontal do quadro.
    var centerXTolerance: CGFloat = 0.14
    /// Faixa aceita para a linha dos olhos (0 = topo do quadro).
    var eyeLineRange: ClosedRange<CGFloat> = 0.24...0.46
    /// Altura do rosto em relação à altura do quadro.
    var faceHeightRange: ClosedRange<CGFloat> = 0.15...0.36
    /// Espaço mínimo entre o topo do quadro e o topo do rosto.
    var minimumHeadroom: CGFloat = 0.05
    /// Quanto o rosto pode encostar nas laterais antes de ser cortado.
    var edgeMargin: CGFloat = 0.01
    /// Folga extra enquanto o enquadramento já está bom, para o sinal não piscar no limite.
    var hysteresis: CGFloat = 0.03

    static let standard = FramingRules()

    /// No retângulo que a Vision devolve, os olhos ficam a cerca de 28% da
    /// altura, contando de cima (medido em gravações reais).
    static let eyeLineFraction: CGFloat = 0.28

    /// Altura da linha dos olhos de um rosto, no mesmo espaço do retângulo.
    static func eyeLine(of face: CGRect) -> CGFloat {
        face.minY + face.height * eyeLineFraction
    }

    /// Retângulo de um rosto com a altura e a linha dos olhos dadas, centralizado.
    static func faceRect(height: CGFloat, eyeLine: CGFloat) -> CGRect {
        let width = height / VerticalCrop.aspect
        return CGRect(x: 0.5 - width / 2, y: eyeLine - height * eyeLineFraction, width: width, height: height)
    }

    /// Elipse-guia do mini-mapa: o rosto ideal no centro da zona aceita.
    var targetZone: CGRect {
        Self.faceRect(
            height: (faceHeightRange.lowerBound + faceHeightRange.upperBound) / 2,
            eyeLine: (eyeLineRange.lowerBound + eyeLineRange.upperBound) / 2
        )
    }
}
