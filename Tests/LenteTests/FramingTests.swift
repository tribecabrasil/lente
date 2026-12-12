import CoreGraphics
import XCTest
@testable import Lente

/// Regras de enquadramento. Os retângulos estão no espaço do recorte vertical:
/// 0...1, origem no canto superior esquerdo.
final class FramingEvaluatorTests: XCTestCase {
    private let evaluator = FramingEvaluator()

    /// Rosto de altura `height` centrado em (`x`, `y`), com a largura que um
    /// rosto quadrado em pixels ocupa num quadro 9:16.
    private func face(x: CGFloat = 0.5, y: CGFloat = 0.35, height: CGFloat = 0.25) -> CGRect {
        let width = height / VerticalCrop.aspect
        return CGRect(x: x - width / 2, y: y - height / 2, width: width, height: height)
    }

    func testNoFaceIsSearching() {
        XCTAssertEqual(evaluator.status(for: nil), .searching)
        XCTAssertEqual(evaluator.status(for: .zero), .searching)
    }

    func testCenteredFaceIsGood() {
        XCTAssertEqual(evaluator.status(for: face()), .good)
    }

    func testTargetZoneItselfIsGood() {
        XCTAssertEqual(evaluator.status(for: FramingRules.standard.targetZone), .good)
    }

    /// A imagem não é espelhada: rosto à esquerda da imagem pede um passo
    /// para a esquerda de quem está sendo filmado.
    func testFaceOnImageLeftAsksToMoveLeft() {
        XCTAssertEqual(evaluator.status(for: face(x: 0.25)), .adjust(.moveLeft))
    }

    func testFaceOnImageRightAsksToMoveRight() {
        XCTAssertEqual(evaluator.status(for: face(x: 0.75)), .adjust(.moveRight))
    }

    func testFaceOutsideTheCropStillGivesADirection() {
        XCTAssertEqual(evaluator.status(for: face(x: -0.4)), .adjust(.moveLeft))
        XCTAssertEqual(evaluator.status(for: face(x: 1.4)), .adjust(.moveRight))
    }

    func testFaceTooHighAsksToMoveDown() {
        XCTAssertEqual(evaluator.status(for: face(y: 0.14)), .adjust(.moveDown))
    }

    func testFaceTooLowAsksToMoveUp() {
        XCTAssertEqual(evaluator.status(for: face(y: 0.7)), .adjust(.moveUp))
    }

    func testSmallFaceAsksToComeCloser() {
        XCTAssertEqual(evaluator.status(for: face(height: 0.08)), .adjust(.comeCloser))
    }

    func testHugeFaceAsksToMoveBack() {
        XCTAssertEqual(evaluator.status(for: face(height: 0.55)), .adjust(.moveBack))
    }

    func testFaceCutByTheSideIsNotGoodEvenInsideTheCenterTolerance() {
        // Com uma tolerância de centro bem larga, quem barra é a lateral cortada.
        var rules = FramingRules.standard
        rules.centerXTolerance = 0.3
        let wide = face(x: 0.31, height: 0.36)
        XCTAssertLessThan(wide.minX, rules.edgeMargin)
        XCTAssertEqual(FramingEvaluator(rules: rules).status(for: wide), .adjust(.moveLeft))
    }

    /// Medidas reais de uma gravação com a tela deitada para trás: o rosto
    /// fica no meio do quadro, com teto sobrando em cima.
    func testFaceInTheMiddleOfTheFrameAsksToMoveUp() {
        let lowFace = CGRect(x: 0.19, y: 0.44, width: 0.53, height: 0.30)
        XCTAssertGreaterThan(FramingRules.eyeLine(of: lowFace), 0.46)
        XCTAssertEqual(evaluator.status(for: lowFace), .adjust(.moveUp))
    }

    func testEyeLineHelpers() {
        let rect = FramingRules.faceRect(height: 0.25, eyeLine: 0.35)
        XCTAssertEqual(FramingRules.eyeLine(of: rect), 0.35, accuracy: 0.0001)
        XCTAssertEqual(rect.midX, 0.5, accuracy: 0.0001)
        XCTAssertEqual(rect.height, 0.25, accuracy: 0.0001)
    }

    func testHysteresisKeepsGoodNearTheLimit() {
        // Um pouco além da tolerância horizontal (0,14).
        let nearLimit = face(x: 0.5 - 0.155)
        XCTAssertEqual(evaluator.status(for: nearLimit, wasGood: false), .adjust(.moveLeft))
        XCTAssertEqual(evaluator.status(for: nearLimit, wasGood: true), .good)
    }
}

final class FramingStabilizerTests: XCTestCase {
    func testStatusNeedsTwoReadingsToChange() {
        var stabilizer = FramingStabilizer()
        XCTAssertEqual(stabilizer.feed(.good), .searching)
        XCTAssertEqual(stabilizer.feed(.good), .good)
    }

    func testSingleOutlierIsIgnored() {
        var stabilizer = FramingStabilizer()
        _ = stabilizer.feed(.good)
        _ = stabilizer.feed(.good)
        XCTAssertEqual(stabilizer.feed(.adjust(.moveLeft)), .good)
        XCTAssertEqual(stabilizer.feed(.good), .good)
        // O contador zerou: outra leitura isolada continua sem efeito.
        XCTAssertEqual(stabilizer.feed(.adjust(.moveLeft)), .good)
    }

    func testLosingTheFaceTakesLonger() {
        var stabilizer = FramingStabilizer()
        _ = stabilizer.feed(.good)
        _ = stabilizer.feed(.good)
        for _ in 0..<3 {
            XCTAssertEqual(stabilizer.feed(.searching), .good)
        }
        XCTAssertEqual(stabilizer.feed(.searching), .searching)
    }

    func testResetGoesBackToSearching() {
        var stabilizer = FramingStabilizer()
        _ = stabilizer.feed(.good)
        _ = stabilizer.feed(.good)
        stabilizer.reset()
        XCTAssertEqual(stabilizer.current, .searching)
    }
}

final class StabilizerTests: XCTestCase {
    func testValueChangesOnlyAfterEnoughRepeats() {
        var stabilizer = Stabilizer(initial: "a")
        XCTAssertEqual(stabilizer.feed("b", confirmations: 3), "a")
        XCTAssertEqual(stabilizer.feed("b", confirmations: 3), "a")
        XCTAssertEqual(stabilizer.feed("b", confirmations: 3), "b")
    }

    func testDifferentCandidateRestartsTheCount() {
        var stabilizer = Stabilizer(initial: "a")
        _ = stabilizer.feed("b", confirmations: 2)
        XCTAssertEqual(stabilizer.feed("c", confirmations: 2), "a")
        XCTAssertEqual(stabilizer.feed("c", confirmations: 2), "c")
    }

    func testScalarSmootherBlendsAndKeepsLastValue() {
        var smoother = ScalarSmoother()
        smoother.responsiveness = 0.5
        XCTAssertEqual(smoother.feed(10), 10)
        XCTAssertEqual(smoother.feed(20) ?? 0, 15, accuracy: 0.0001)
        XCTAssertEqual(smoother.feed(nil) ?? 0, 15, accuracy: 0.0001)
    }
}

final class FaceSmootherTests: XCTestCase {
    func testFirstReadingPassesThrough() {
        var smoother = FaceSmoother()
        let face = CGRect(x: 0.2, y: 0.2, width: 0.4, height: 0.3)
        XCTAssertEqual(smoother.feed(face), face)
    }

    func testNextReadingMovesHalfway() {
        var smoother = FaceSmoother()
        _ = smoother.feed(CGRect(x: 0.2, y: 0.2, width: 0.4, height: 0.2))
        let blended = smoother.feed(CGRect(x: 0.4, y: 0.4, width: 0.4, height: 0.4))
        XCTAssertEqual(blended?.minX ?? 0, 0.3, accuracy: 0.0001)
        XCTAssertEqual(blended?.height ?? 0, 0.3, accuracy: 0.0001)
    }

    func testMissingFaceKeepsTheLastPosition() {
        var smoother = FaceSmoother()
        let face = CGRect(x: 0.2, y: 0.2, width: 0.4, height: 0.3)
        _ = smoother.feed(face)
        XCTAssertEqual(smoother.feed(nil), face)
    }
}

final class FramingReadingTests: XCTestCase {
    func testTinyMovementIsNotWorthRedrawing() {
        let first = FramingReading(status: .good, face: CGRect(x: 0.3, y: 0.3, width: 0.4, height: 0.25))
        let second = FramingReading(status: .good, face: CGRect(x: 0.302, y: 0.3, width: 0.4, height: 0.25))
        XCTAssertFalse(second.differsVisibly(from: first))
    }

    func testStatusChangeIsAlwaysVisible() {
        let rect = CGRect(x: 0.3, y: 0.3, width: 0.4, height: 0.25)
        let first = FramingReading(status: .good, face: rect)
        let second = FramingReading(status: .adjust(.moveLeft), face: rect)
        XCTAssertTrue(second.differsVisibly(from: first))
        XCTAssertTrue(first.differsVisibly(from: nil))
    }
}
