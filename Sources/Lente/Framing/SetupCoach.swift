import CoreGraphics

/// Limites da preparação. São mais exigentes que os do sinal de gravação:
/// aqui a ideia é chegar ao enquadramento que favorece a pessoa.
struct CoachRules: Equatable {
    /// Abertura aceitável da tela do Mac, em graus (90 = reta).
    /// Acima disso a câmera aponta para cima e filma de baixo.
    var screenAngleRange: ClosedRange<Double> = 84...106
    /// Inclinação do rosto vista pela câmera, em graus. Muito negativa: a
    /// câmera está abaixo do rosto. Muito positiva: a pessoa olha para baixo.
    var pitchRange: ClosedRange<Double> = -9...16
    /// Altura do rosto em relação ao quadro: ombros aparecendo, sem deformar.
    var faceHeightRange: ClosedRange<CGFloat> = 0.17...0.31
    var centerXTolerance: CGFloat = 0.10
    /// Linha dos olhos no terço de cima do quadro.
    var eyeLineRange: ClosedRange<CGFloat> = 0.27...0.41
    var minimumHeadroom: CGFloat = 0.06
    var maxRoll: Double = 8
    var maxYaw: Double = 14
    var faceLightRange: ClosedRange<Double> = 0.33...0.86
    /// Quanto o fundo pode ser mais claro que o rosto antes de virar contraluz.
    var maxBacklight: Double = 0.22
    /// Contraluz só incomoda quando o rosto fica abaixo deste brilho.
    var backlightFaceLimit: Double = 0.45
    var maxSideDifference: Double = 0.26

    // Folgas aplicadas ao que já estava aprovado, para o aviso não piscar no limite.
    var angleSlack: Double = 3
    var geometrySlack: CGFloat = 0.025
    var lightSlack: Double = 0.03

    static let standard = CoachRules()

    /// O rosto ideal, desenhado como guia sobre a imagem.
    var idealFace: CGRect {
        FramingRules.faceRect(
            height: (faceHeightRange.lowerBound + faceHeightRange.upperBound) / 2,
            eyeLine: idealEyeLine
        )
    }

    var idealEyeLine: CGFloat {
        (eyeLineRange.lowerBound + eyeLineRange.upperBound) / 2
    }
}

/// O treinador de enquadramento: transforma as medidas do quadro em uma
/// lista de pontos conferidos e em orientações do que fazer. Lógica pura.
struct SetupCoach {
    var rules: CoachRules = .standard

    /// - Parameters:
    ///   - sample: medidas do rosto, ou `nil` se não há rosto no quadro.
    ///   - screenAngle: abertura da tela do Mac em graus, quando a câmera é a do Mac.
    ///   - previous: pontos do relatório anterior, para dar folga ao que já estava aprovado.
    func checks(
        for sample: FaceSample?, screenAngle: Double?, previous: [CoachCheck] = []
    ) -> [CoachCheck] {
        CoachTopic.allCases.map { topic in
            let wasOK = previous.first { $0.topic == topic }?.state.isOK ?? false
            return CoachCheck(topic: topic, state: state(of: topic, sample, screenAngle, wasOK))
        }
    }

    private func state(
        of topic: CoachTopic, _ sample: FaceSample?, _ screenAngle: Double?, _ wasOK: Bool
    ) -> CoachState {
        if topic == .angle { return angle(sample, screenAngle, wasOK) }
        guard let sample, sample.rect.width > 0, sample.rect.height > 0 else { return .waiting }
        switch topic {
        case .angle: return .waiting
        case .distance: return distance(sample.rect, wasOK)
        case .position: return position(sample.rect, onScreenCamera: screenAngle != nil, wasOK)
        case .head: return head(sample, wasOK)
        case .light: return light(sample.light, wasOK)
        }
    }

    // MARK: - Pontos conferidos

    private func angle(_ sample: FaceSample?, _ screenAngle: Double?, _ wasOK: Bool) -> CoachState {
        let slack = wasOK ? rules.angleSlack : 0
        if let screenAngle {
            if screenAngle > rules.screenAngleRange.upperBound + slack {
                return .fix(
                    "A tela está deitada para trás: a câmera filma você de baixo e pega o teto. "
                        + "Apoie o Mac em livros, até a lente ficar na altura dos olhos, "
                        + "e deixe a tela quase reta."
                )
            }
            if screenAngle < rules.screenAngleRange.lowerBound - slack {
                return .fix("A tela está fechada demais. Abra até ela ficar quase reta.")
            }
        }
        guard let pitch = sample?.pitch else { return screenAngle == nil ? .waiting : .ok }
        if pitch < rules.pitchRange.lowerBound - slack {
            return .fix(
                "A câmera está abaixo do seu rosto e filma você de baixo. "
                    + "Suba a câmera até a lente ficar na altura dos olhos."
            )
        }
        if pitch > rules.pitchRange.upperBound + slack {
            return .fix("O seu rosto está voltado para baixo. Levante o queixo e olhe na direção da lente.")
        }
        return .ok
    }

    private func distance(_ face: CGRect, _ wasOK: Bool) -> CoachState {
        let slack = wasOK ? rules.geometrySlack : 0
        if face.height > rules.faceHeightRange.upperBound + slack {
            return .fix("Você está perto demais, e isso deforma o rosto. Afaste-se até os ombros aparecerem.")
        }
        if face.height < rules.faceHeightRange.lowerBound - slack {
            return .fix("Você está longe. Chegue mais perto da câmera.")
        }
        return .ok
    }

    /// - Parameter onScreenCamera: a câmera fica na tela do Mac, então inclinar
    ///   a tela é o jeito de apontá-la; em outras câmeras, inclina-se a própria câmera.
    private func position(_ face: CGRect, onScreenCamera: Bool, _ wasOK: Bool) -> CoachState {
        let slack = wasOK ? rules.geometrySlack : 0
        let tiltDown = onScreenCamera ? "traga a tela um pouco para a frente" : "incline a câmera um pouco para baixo"
        let tiltUp = onScreenCamera ? "incline a tela um pouco para trás" : "incline a câmera um pouco para cima"
        // Imagem não espelhada: rosto à esquerda da imagem pede um passo para
        // a esquerda de quem está sendo filmado.
        let tolerance = rules.centerXTolerance + slack
        if face.midX < 0.5 - tolerance {
            return .fix("Vá um pouco para a sua esquerda, até ficar no centro.")
        }
        if face.midX > 0.5 + tolerance {
            return .fix("Vá um pouco para a sua direita, até ficar no centro.")
        }
        let eyeLine = FramingRules.eyeLine(of: face)
        if eyeLine > rules.eyeLineRange.upperBound + slack {
            return .fix(
                "O seu rosto está baixo no quadro e sobra espaço em cima. "
                    + "Sente-se mais alto ou \(tiltDown), "
                    + "até os olhos chegarem à linha marcada."
            )
        }
        if eyeLine < rules.eyeLineRange.lowerBound - slack || face.minY < rules.minimumHeadroom - slack {
            return .fix("A sua cabeça está encostando no topo do quadro. Desça um pouco ou \(tiltUp).")
        }
        return .ok
    }

    private func head(_ sample: FaceSample, _ wasOK: Bool) -> CoachState {
        let slack = wasOK ? rules.angleSlack : 0
        if let roll = sample.roll, abs(roll) > rules.maxRoll + slack {
            return .fix("A sua cabeça está tombada para o lado. Endireite-a.")
        }
        if let yaw = sample.yaw, abs(yaw) > rules.maxYaw + slack {
            return .fix("O seu rosto está virado de lado. Fique de frente para a câmera.")
        }
        return .ok
    }

    private func light(_ reading: LightReading?, _ wasOK: Bool) -> CoachState {
        // Sem medida de luz (formato de imagem não suportado), não trava a preparação.
        guard let reading else { return .ok }
        let slack = wasOK ? rules.lightSlack : 0
        if reading.face < rules.faceLightRange.lowerBound - slack {
            return .fix("O seu rosto está escuro. Fique de frente para uma janela ou acenda uma luz atrás da câmera.")
        }
        if reading.background - reading.face > rules.maxBacklight + slack,
           reading.face < rules.backlightFaceLimit + slack {
            return .fix("Há uma luz forte atrás de você, e ela escurece o rosto. Vire-se para ficar de frente para a luz.")
        }
        if reading.face > rules.faceLightRange.upperBound + slack {
            return .fix("A luz no rosto está forte demais. Afaste-se dela ou diminua a intensidade.")
        }
        if reading.sideDifference > rules.maxSideDifference + slack {
            return .fix("A luz bate só de um lado do rosto. Gire o corpo um pouco na direção dela.")
        }
        return .ok
    }
}
