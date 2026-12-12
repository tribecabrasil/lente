import AVFoundation
import CoreVideo
import XCTest
@testable import Lente

/// Testa o caminho de gravação sem câmera: quadros e áudio sintéticos entram,
/// e o arquivo .mp4 que sai é aberto e conferido.
final class FrameRendererTests: XCTestCase {
    /// Quadro 16:9 com três faixas verticais (vermelho, verde, azul). O verde
    /// ocupa o centro; a metade de cima do verde é clara e a de baixo, escura.
    func testRendersTheCenterCropUpright() throws {
        let source = try SyntheticMedia.bandedFrame(width: 1920, height: 1080)
        let destination = try SyntheticMedia.emptyFrame(width: 1080, height: 1920)

        XCTAssertTrue(FrameRenderer().render(source, into: destination))

        let top = SyntheticMedia.pixel(in: destination, x: 540, y: 300)
        let bottom = SyntheticMedia.pixel(in: destination, x: 540, y: 1600)
        let leftEdge = SyntheticMedia.pixel(in: destination, x: 12, y: 300)
        let rightEdge = SyntheticMedia.pixel(in: destination, x: 1067, y: 300)

        // Só o verde do centro aparece, de lado a lado.
        for sample in [top, leftEdge, rightEdge] {
            XCTAssertGreaterThan(sample.green, 200)
            XCTAssertLessThan(sample.red, 60)
            XCTAssertLessThan(sample.blue, 60)
        }
        // A parte clara continua em cima: a imagem não foi invertida.
        XCTAssertGreaterThan(top.green, bottom.green + 80)
    }

    func testNativePortraitFrameIsCopiedWithoutScaling() throws {
        let source = try SyntheticMedia.bandedFrame(width: 1080, height: 1920)
        let destination = try SyntheticMedia.emptyFrame(width: 1080, height: 1920)
        XCTAssertTrue(FrameRenderer().render(source, into: destination))

        // As três faixas continuam lá: nada foi cortado.
        XCTAssertGreaterThan(SyntheticMedia.pixel(in: destination, x: 100, y: 400).red, 200)
        XCTAssertGreaterThan(SyntheticMedia.pixel(in: destination, x: 540, y: 400).green, 200)
        XCTAssertGreaterThan(SyntheticMedia.pixel(in: destination, x: 980, y: 400).blue, 200)
    }
}

final class VerticalRecorderTests: XCTestCase {
    private let queue = DispatchQueue(label: "lente.teste.amostras")
    private var url: URL!

    override func setUp() {
        url = FileManager.default.temporaryDirectory
            .appendingPathComponent("lente-teste-\(UUID().uuidString).mp4")
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: url)
    }

    func testRecordsVerticalVideoWithAudio() async throws {
        let recorder = VerticalRecorder(queue: queue)
        try await start(recorder, audioSettings: SyntheticMedia.aacSettings)

        // 45 quadros a 30 fps (1,5 s), cada um seguido do trecho de áudio correspondente.
        let frame = try SyntheticMedia.bandedFrame(width: 1920, height: 1080)
        for index in 0..<45 {
            let time = CMTime(value: CMTimeValue(index), timescale: 30)
            let video = try SyntheticMedia.videoSample(frame, at: time)
            let audio = try SyntheticMedia.audioSample(at: time, duration: 1.0 / 30)
            queue.sync {
                recorder.appendVideo(video)
                recorder.appendAudio(audio)
            }
            try await Task.sleep(for: .milliseconds(12))
        }

        let saved = try await stop(recorder)
        XCTAssertEqual(saved, url)

        let asset = AVURLAsset(url: saved)
        let duration = try await asset.load(.duration).seconds
        XCTAssertEqual(duration, 1.5, accuracy: 0.25)

        let videoTracks = try await asset.loadTracks(withMediaType: .video)
        XCTAssertEqual(videoTracks.count, 1)
        let size = try await videoTracks[0].load(.naturalSize)
        XCTAssertEqual(size, CGSize(width: 1080, height: 1920))

        let audioTracks = try await asset.loadTracks(withMediaType: .audio)
        XCTAssertEqual(audioTracks.count, 1)
    }

    func testRecordsWithoutMicrophone() async throws {
        let recorder = VerticalRecorder(queue: queue)
        try await start(recorder, audioSettings: nil)

        let frame = try SyntheticMedia.bandedFrame(width: 1080, height: 1920)
        for index in 0..<20 {
            let video = try SyntheticMedia.videoSample(frame, at: CMTime(value: CMTimeValue(index), timescale: 30))
            queue.sync { recorder.appendVideo(video) }
            try await Task.sleep(for: .milliseconds(12))
        }

        let asset = AVURLAsset(url: try await stop(recorder))
        let videoTracks = try await asset.loadTracks(withMediaType: .video)
        let audioTracks = try await asset.loadTracks(withMediaType: .audio)
        XCTAssertEqual(videoTracks.count, 1)
        XCTAssertTrue(audioTracks.isEmpty)
    }

    func testStoppingWithoutFramesFailsAndLeavesNoFile() async throws {
        let recorder = VerticalRecorder(queue: queue)
        try await start(recorder, audioSettings: nil)
        do {
            _ = try await stop(recorder)
            XCTFail("Deveria falhar: nenhum quadro foi gravado")
        } catch {
            XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
        }
    }

    func testStoppingWhenIdleReportsNotRecording() async {
        let recorder = VerticalRecorder(queue: queue)
        do {
            _ = try await stop(recorder)
            XCTFail("Deveria falhar: não havia gravação")
        } catch let error as VerticalRecorder.RecorderError {
            guard case .notRecording = error else { return XCTFail("Erro inesperado: \(error)") }
        } catch {
            XCTFail("Erro inesperado: \(error)")
        }
    }

    // MARK: - Apoio

    private func start(_ recorder: VerticalRecorder, audioSettings: [String: Any]?) async throws {
        let target = url!
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            recorder.start(url: target, audioSettings: audioSettings) { continuation.resume(with: $0) }
        }
    }

    private func stop(_ recorder: VerticalRecorder) async throws -> URL {
        try await withCheckedThrowingContinuation { continuation in
            recorder.stop { continuation.resume(with: $0) }
        }
    }
}
