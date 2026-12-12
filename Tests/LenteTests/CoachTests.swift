import CoreGraphics
import XCTest
@testable import Lente

/// A preparação ("Preparar"): das medidas do quadro às orientações.
final class SetupCoachTests: XCTestCase {
    private let coach = SetupCoach()
    private let goodLight = LightReading(face: 0.56, background: 0.62, sideDifference: 0.06)

    /// Amostra bem enquadrada, com os ajustes pedidos.
    private func sample(
        height: CGFloat = 0.24, eyeLine: CGFloat = 0.34, centerX: CGFloat = 0.5,
        roll: Double? = 1, yaw: Double? = 2, pitch: Double? = 2, light: LightReading? = nil
    ) -> FaceSample {
        let rect = FramingRules.faceRect(height: height, eyeLine: eyeLine)
            .offsetBy(dx: centerX - 0.5, dy: 0)
        return FaceSample(rect: rect, roll: roll, yaw: yaw, pitch: pitch, light: light ?? goodLight)
    }

    private func state(
        _ topic: CoachTopic, _ sample: FaceSample?, screenAngle: Double? = 96, previous: [CoachCheck] = []
    ) -> CoachState {
        let checks = coach.checks(for: sample, screenAngle: screenAngle, previous: previous)
        return checks.first { $0.topic == topic }!.state
    }

    private func report(_ sample: FaceSample?, screenAngle: Double? = 96) -> CoachReport {
        CoachReport(
            checks: coach.checks(for: sample, screenAngle: screenAngle),
            hasFace: sample != nil,
            screenAngle: screenAngle.map { Int($0) }
        )
    }

    // MARK: - Tudo certo

    func testGoodSetupIsReady() {
        let result = report(sample())
        XCTAssertTrue(result.isReady)
        XCTAssertNil(result.pending)
        XCTAssertEqual(result.headline, "Tudo certo. Você está bem enquadrado.")
    }

    func testIdealFaceFromTheRulesIsApproved() {
        let ideal = FaceSample(rect: CoachRules.standard.idealFace, roll: 0, yaw: 0, pitch: 0, light: goodLight)
        XCTAssertTrue(report(ideal).isReady)
    }

    func testChecksComeInFixingOrder() {
        let topics = coach.checks(for: sample(), screenAngle: 96).map(\.topic)
        XCTAssertEqual(topics, [.angle, .distance, .position, .head, .light])
    }

    // MARK: - Ângulo da câmera

    /// A tela a 132°, como medido no Mac de quem pediu este recurso.
    func testScreenTiltedBackAsksToRaiseTheMac() {
        let advice = state(.angle, sample(), screenAngle: 132).advice
        XCTAssertEqual(advice?.contains("deitada para trás"), true)
        XCTAssertEqual(advice?.contains("altura dos olhos"), true)
    }

    func testScreenTooClosedAsksToOpenIt() {
        XCTAssertEqual(state(.angle, sample(), screenAngle: 70).advice?.contains("fechada demais"), true)
    }

    func testScreenNearUprightIsFine() {
        XCTAssertEqual(state(.angle, sample(), screenAngle: 90), .ok)
        XCTAssertEqual(state(.angle, sample(), screenAngle: 105), .ok)
    }

    func testScreenAngleIsCheckedEvenWithoutAFace() {
        let result = report(nil, screenAngle: 132)
        XCTAssertNotNil(result.state(of: .angle).advice)
        XCTAssertEqual(result.state(of: .distance), .waiting)
        XCTAssertEqual(result.headline, result.state(of: .angle).advice)
    }

    func testWithoutScreenSensorThePitchTellsTheCameraIsLow() {
        let low = state(.angle, sample(pitch: -15), screenAngle: nil)
        XCTAssertEqual(low.advice?.contains("abaixo do seu rosto"), true)
        XCTAssertEqual(state(.angle, sample(pitch: -3), screenAngle: nil), .ok)
    }

    func testLookingDownAsksToRaiseTheChin() {
        let down = state(.angle, sample(pitch: 22), screenAngle: nil)
        XCTAssertEqual(down.advice?.contains("Levante o queixo"), true)
    }

    func testWithoutSensorAndWithoutFaceTheAngleWaits() {
        XCTAssertEqual(state(.angle, nil, screenAngle: nil), .waiting)
    }

    // MARK: - Distância e posição

    /// Vídeo original: rosto com mais da metade da altura do quadro.
    func testFaceFillingTheFrameIsTooClose() {
        XCTAssertEqual(state(.distance, sample(height: 0.52)).advice?.contains("perto demais"), true)
    }

    func testSmallFaceIsTooFar() {
        XCTAssertEqual(state(.distance, sample(height: 0.10)).advice?.contains("longe"), true)
    }

    /// Primeiras gravações no app: olhos no meio do quadro, teto em cima.
    func testEyesInTheMiddleOfTheFrameLeaveTooMuchHeadroom() {
        let recorded = FaceSample(
            rect: CGRect(x: 0.19, y: 0.419, width: 0.533, height: 0.30),
            roll: -1, yaw: 5, pitch: -1, light: goodLight
        )
        XCTAssertEqual(state(.distance, recorded), .ok)
        XCTAssertEqual(state(.position, recorded).advice?.contains("sobra espaço em cima"), true)
    }

    func testHeadTouchingTheTopAsksToGoDown() {
        XCTAssertEqual(state(.position, sample(eyeLine: 0.12)).advice?.contains("topo do quadro"), true)
    }

    /// Com a câmera do Mac, quem se inclina é a tela; com iPhone ou webcam, a câmera.
    func testTiltAdviceNamesTheRightThingToMove() {
        let low = sample(eyeLine: 0.5)
        XCTAssertEqual(state(.position, low, screenAngle: 96).advice?.contains("traga a tela"), true)
        XCTAssertEqual(state(.position, low, screenAngle: nil).advice?.contains("incline a câmera"), true)
        let high = sample(eyeLine: 0.12)
        XCTAssertEqual(state(.position, high, screenAngle: 96).advice?.contains("incline a tela"), true)
        XCTAssertEqual(state(.position, high, screenAngle: nil).advice?.contains("incline a câmera"), true)
    }

    /// A imagem não é espelhada: rosto à esquerda da imagem pede um passo
    /// para a esquerda de quem está sendo filmado.
    func testOffCenterGivesDirectionFromThePersonsPointOfView() {
        XCTAssertEqual(state(.position, sample(centerX: 0.30)).advice?.contains("sua esquerda"), true)
        XCTAssertEqual(state(.position, sample(centerX: 0.70)).advice?.contains("sua direita"), true)
    }

    // MARK: - Cabeça e luz

    func testTiltedOrTurnedHeadIsFlagged() {
        XCTAssertEqual(state(.head, sample(roll: 13)).advice?.contains("tombada"), true)
        XCTAssertEqual(state(.head, sample(yaw: -20)).advice?.contains("virado de lado"), true)
        XCTAssertEqual(state(.head, sample(roll: nil, yaw: nil)), .ok)
    }

    func testLightProblems() {
        let dark = LightReading(face: 0.22, background: 0.30, sideDifference: 0.03)
        let backlit = LightReading(face: 0.38, background: 0.74, sideDifference: 0.03)
        let harsh = LightReading(face: 0.93, background: 0.50, sideDifference: 0.03)
        let oneSided = LightReading(face: 0.55, background: 0.50, sideDifference: 0.33)
        XCTAssertEqual(state(.light, sample(light: dark)).advice?.contains("escuro"), true)
        XCTAssertEqual(state(.light, sample(light: backlit)).advice?.contains("atrás de você"), true)
        XCTAssertEqual(state(.light, sample(light: harsh)).advice?.contains("forte demais"), true)
        XCTAssertEqual(state(.light, sample(light: oneSided)).advice?.contains("só de um lado"), true)
    }

    /// Parede branca atrás de um rosto bem iluminado não é contraluz.
    func testBrightWallBehindAWellLitFaceIsFine() {
        let whiteWall = LightReading(face: 0.55, background: 0.80, sideDifference: 0.19)
        XCTAssertEqual(state(.light, sample(light: whiteWall)), .ok)
    }

    // MARK: - Estabilidade e mensagem principal

    func testApprovedCheckGetsSlackAtTheLimit() {
        let borderline = sample(eyeLine: 0.425) // limite: 0,41
        XCTAssertNotNil(state(.position, borderline).advice)
        let approved = [CoachCheck(topic: .position, state: .ok)]
        XCTAssertEqual(state(.position, borderline, previous: approved), .ok)
    }

    func testHeadlineShowsOneFixAtATimeInOrder() {
        // Tela deitada E perto demais: primeiro o ângulo.
        let both = report(sample(height: 0.5), screenAngle: 130)
        XCTAssertEqual(both.pending?.topic, .angle)
        XCTAssertEqual(both.headline, both.state(of: .angle).advice)
        XCTAssertFalse(both.isReady)
    }

    func testHeadlineWithoutFace() {
        XCTAssertEqual(
            report(nil, screenAngle: 96).headline,
            "Não encontrei o seu rosto. Sente-se de frente para a câmera."
        )
        XCTAssertFalse(CoachReport.waiting.isReady)
    }
}

final class LightMeterTests: XCTestCase {
    /// Rosto na Vision: normalizado, origem embaixo à esquerda.
    private let visionFace = CGRect(x: 0.3, y: 0.55, width: 0.4, height: 0.25)
    /// O mesmo rosto em pixels de um quadro 540×960 (linha 0 no topo).
    private let pixelFace = CGRect(x: 162, y: 192, width: 216, height: 240)

    func testMeasuresFaceAndBackgroundSeparately() throws {
        let frame = try SyntheticMedia.grayFrame(
            width: 540, height: 960, gray: 0.8, patches: [(pixelFace, 0.4)]
        )
        let reading = try XCTUnwrap(LightMeter.measure(frame, faceInVisionSpace: visionFace))
        XCTAssertEqual(reading.face, 0.4, accuracy: 0.02)
        XCTAssertEqual(reading.background, 0.8, accuracy: 0.02)
        XCTAssertEqual(reading.sideDifference, 0, accuracy: 0.02)
    }

    func testMeasuresLightComingFromOneSide() throws {
        let leftHalf = CGRect(x: pixelFace.minX, y: pixelFace.minY, width: pixelFace.width / 2, height: pixelFace.height)
        let frame = try SyntheticMedia.grayFrame(
            width: 540, height: 960, gray: 0.5, patches: [(pixelFace, 0.7), (leftHalf, 0.3)]
        )
        let reading = try XCTUnwrap(LightMeter.measure(frame, faceInVisionSpace: visionFace))
        XCTAssertEqual(reading.sideDifference, 0.4, accuracy: 0.03)
        XCTAssertEqual(reading.face, 0.5, accuracy: 0.03)
    }

    /// A roupa (abaixo do queixo) não conta como fundo.
    func testClothesBelowTheChinAreNotBackground() throws {
        let clothes = CGRect(x: 0, y: pixelFace.maxY, width: 540, height: 960 - pixelFace.maxY)
        let frame = try SyntheticMedia.grayFrame(
            width: 540, height: 960, gray: 0.7, patches: [(clothes, 0.05), (pixelFace, 0.5)]
        )
        let reading = try XCTUnwrap(LightMeter.measure(frame, faceInVisionSpace: visionFace))
        XCTAssertEqual(reading.background, 0.7, accuracy: 0.02)
    }

    func testFaceOutsideTheVerticalCropGivesNoReading() throws {
        // Quadro 16:9: o recorte vertical fica no centro; este rosto está na borda esquerda.
        let frame = try SyntheticMedia.grayFrame(width: 960, height: 540, gray: 0.5)
        let offCrop = CGRect(x: 0.02, y: 0.4, width: 0.12, height: 0.3)
        XCTAssertNil(LightMeter.measure(frame, faceInVisionSpace: offCrop))
    }
}
