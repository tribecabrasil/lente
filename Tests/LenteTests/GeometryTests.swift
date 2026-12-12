import CoreGraphics
import XCTest
@testable import Lente

/// Recorte vertical e escolha do formato de câmera.
final class VerticalCropTests: XCTestCase {
    func testLandscapeFullHDCropsTheSides() {
        let crop = VerticalCrop.cropRect(sourceWidth: 1920, sourceHeight: 1080)
        XCTAssertEqual(crop.height, 1080)
        XCTAssertEqual(crop.width, 606) // 607,5 arredondado para baixo, par
        XCTAssertEqual(crop.minX, 657)
        XCTAssertEqual(crop.minY, 0)
    }

    func testFourByThreeFromIPhone() {
        let crop = VerticalCrop.cropRect(sourceWidth: 1920, sourceHeight: 1440)
        XCTAssertEqual(crop.size, CGSize(width: 810, height: 1440))
        XCTAssertEqual(crop.midX, 960)
    }

    func testNativePortraitUsesTheWholeFrame() {
        let crop = VerticalCrop.cropRect(sourceWidth: 1080, sourceHeight: 1920)
        XCTAssertEqual(crop, CGRect(x: 0, y: 0, width: 1080, height: 1920))
    }

    func testFrameNarrowerThanNineBySixteenCropsTopAndBottom() {
        let crop = VerticalCrop.cropRect(sourceWidth: 1000, sourceHeight: 2000)
        XCTAssertEqual(crop.width, 1000)
        XCTAssertEqual(crop.height, 1776)
        XCTAssertEqual(crop.minY, 112)
    }

    func testCropIsAlwaysInsideTheFrameWithEvenSides() {
        let sizes = [(640, 480), (1280, 720), (1552, 1552), (1328, 1760), (3840, 2160), (1, 1)]
        for (width, height) in sizes {
            let crop = VerticalCrop.cropRect(sourceWidth: width, sourceHeight: height)
            XCTAssertGreaterThanOrEqual(crop.minX, 0)
            XCTAssertGreaterThanOrEqual(crop.minY, 0)
            XCTAssertLessThanOrEqual(crop.maxX, CGFloat(width))
            XCTAssertLessThanOrEqual(crop.maxY, CGFloat(height))
            XCTAssertEqual(Int(crop.width) % 2, 0)
            XCTAssertEqual(Int(crop.height) % 2, 0)
        }
    }

    func testInvalidSizeGivesEmptyCrop() {
        XCTAssertEqual(VerticalCrop.cropRect(sourceWidth: 0, sourceHeight: 1080), .zero)
    }

    func testVisionRectAtFrameCenterMapsToCropCenter() {
        // Rosto de 10% da largura do quadro 16:9, bem no centro.
        let vision = CGRect(x: 0.45, y: 0.4, width: 0.1, height: 0.2)
        let face = VerticalCrop.normalizedInCrop(visionRect: vision, sourceWidth: 1920, sourceHeight: 1080)
        XCTAssertEqual(face.midX, 0.5, accuracy: 0.001)
        XCTAssertEqual(face.midY, 0.5, accuracy: 0.001)
        XCTAssertEqual(face.height, 0.2, accuracy: 0.001)
        XCTAssertEqual(face.width, 192.0 / 606.0, accuracy: 0.001)
    }

    func testVisionOriginIsFlippedToTopLeft() {
        // Na Vision, y = 0,8 fica perto do topo da imagem.
        let vision = CGRect(x: 0.4, y: 0.8, width: 0.2, height: 0.1)
        let face = VerticalCrop.normalizedInCrop(visionRect: vision, sourceWidth: 1080, sourceHeight: 1920)
        XCTAssertEqual(face.minY, 0.1, accuracy: 0.001)
        XCTAssertEqual(face.minX, 0.4, accuracy: 0.001)
    }

    func testFaceOutsideTheCropLeavesTheUnitRange() {
        // Rosto colado na borda esquerda do quadro 16:9: fora do recorte central.
        let vision = CGRect(x: 0.0, y: 0.4, width: 0.1, height: 0.2)
        let face = VerticalCrop.normalizedInCrop(visionRect: vision, sourceWidth: 1920, sourceHeight: 1080)
        XCTAssertLessThan(face.maxX, 0)
    }

    func testDenormalizeScalesIntoBounds() {
        let rect = VerticalCrop.denormalize(
            CGRect(x: 0.25, y: 0.5, width: 0.5, height: 0.25),
            in: CGRect(x: 10, y: 20, width: 100, height: 200)
        )
        XCTAssertEqual(rect, CGRect(x: 35, y: 120, width: 50, height: 50))
    }
}

final class FormatSelectorTests: XCTestCase {
    private func candidate(_ width: Int, _ height: Int, _ rate: Double = 30) -> FormatCandidate {
        FormatCandidate(width: width, height: height, maxFrameRate: rate)
    }

    /// Formatos reais da câmera embutida de um MacBook com câmera de 12 MP.
    func testMacCameraPrefersNativePortrait() {
        let formats = [
            candidate(1920, 1080), candidate(1280, 720), candidate(1080, 1920),
            candidate(1760, 1328), candidate(640, 480), candidate(1328, 1760),
            candidate(1552, 1552),
        ]
        let best = FormatSelector.bestIndex(among: formats)
        XCTAssertEqual(best.map { formats[$0] }, candidate(1080, 1920))
    }

    /// Formatos reais do iPhone como câmera de continuidade.
    func testIPhonePrefersTallestFormatAtThirtyFrames() {
        let formats = [
            candidate(640, 480, 30), candidate(640, 480, 60),
            candidate(1280, 720, 30), candidate(1280, 720, 60),
            candidate(1920, 1080, 30), candidate(1920, 1080, 60),
            candidate(1920, 1440, 60), candidate(1920, 1440, 30),
        ]
        let best = FormatSelector.bestIndex(among: formats)
        XCTAssertEqual(best.map { formats[$0] }, candidate(1920, 1440, 30))
    }

    func testAmongFormatsThatReachFullHDPicksTheSmallest() {
        let formats = [candidate(3840, 2160), candidate(1080, 1920), candidate(2160, 3840)]
        let best = FormatSelector.bestIndex(among: formats)
        XCTAssertEqual(best.map { formats[$0] }, candidate(1080, 1920))
    }

    func testSlowFormatsAreAvoidedWhenThereIsAChoice() {
        let formats = [candidate(1920, 1440, 15), candidate(1920, 1080, 30)]
        let best = FormatSelector.bestIndex(among: formats)
        XCTAssertEqual(best.map { formats[$0] }, candidate(1920, 1080, 30))
    }

    func testSlowFormatIsUsedWhenItIsTheOnlyOne() {
        let formats = [candidate(1280, 720, 15)]
        XCTAssertEqual(FormatSelector.bestIndex(among: formats), 0)
    }

    func testNoFormatsGivesNil() {
        XCTAssertNil(FormatSelector.bestIndex(among: []))
    }
}
