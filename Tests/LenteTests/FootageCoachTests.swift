import AppKit
import AVFoundation
import XCTest
@testable import Lente

/// Ferramenta de calibração: passa imagens reais (quadros de gravações) pelo
/// mesmo caminho da câmera — detecção de rosto, medidor de luz e treinador —
/// e imprime o que a tela "Preparar" diria de cada uma.
///
///     LENTE_FOOTAGE_DIR=/pasta/com/jpgs swift test --filter FootageCoachTests
final class FootageCoachTests: XCTestCase {
    func testPrintCoachReportForEachImage() async throws {
        guard let folder = ProcessInfo.processInfo.environment["LENTE_FOOTAGE_DIR"] else {
            throw XCTSkip("Defina LENTE_FOOTAGE_DIR com uma pasta de imagens para calibrar.")
        }
        let directory = URL(fileURLWithPath: folder, isDirectory: true)
        let images = try FileManager.default
            .contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { ["jpg", "jpeg", "png"].contains($0.pathExtension.lowercased()) }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        XCTAssertFalse(images.isEmpty, "Nenhuma imagem em \(folder)")

        for url in images {
            let report = try await coachReport(for: url)
            let summary = report.checks.map { check -> String in
                switch check.state {
                case .ok: "\(check.topic.rawValue)=ok"
                case .waiting: "\(check.topic.rawValue)=…"
                case .fix: "\(check.topic.rawValue)=AJUSTAR"
                }
            }.joined(separator: " ")
            print("FOOTAGE \(url.lastPathComponent): \(summary)\n        → \(report.headline)")
        }
    }

    /// Alimenta o monitor com o mesmo quadro várias vezes, como a câmera faria,
    /// até o relatório estabilizar.
    private func coachReport(for url: URL) async throws -> CoachReport {
        let buffer = try pixelBuffer(from: url)
        let monitor = FaceFramingMonitor()
        let latest = LatestReport()
        monitor.onCoachReport = { latest.value = $0 }
        monitor.reset(screenAngleSensor: nil)

        for index in 0..<10 {
            let sample = try SyntheticMedia.videoSample(buffer, at: CMTime(value: CMTimeValue(index), timescale: 8))
            monitor.consider(sample)
            try await Task.sleep(for: .milliseconds(140))
        }
        try await Task.sleep(for: .milliseconds(200))
        return latest.value ?? .waiting
    }

    private func pixelBuffer(from url: URL) throws -> CVPixelBuffer {
        let image = try XCTUnwrap(NSImage(contentsOf: url)?.cgImage(forProposedRect: nil, context: nil, hints: nil))
        let buffer = try SyntheticMedia.emptyFrame(width: image.width, height: image.height)
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        let context = try XCTUnwrap(CGContext(
            data: CVPixelBufferGetBaseAddress(buffer),
            width: image.width, height: image.height, bitsPerComponent: 8,
            bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        ))
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return buffer
    }
}

/// Último relatório recebido (os avisos chegam na thread principal).
private final class LatestReport: @unchecked Sendable {
    var value: CoachReport?
}
