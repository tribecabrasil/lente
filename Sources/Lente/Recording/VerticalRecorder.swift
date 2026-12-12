import AVFoundation

/// Grava o vídeo vertical em .mp4 (H.264 + AAC) a partir das amostras da câmera.
///
/// `appendVideo` e `appendAudio` devem ser chamados na fila passada ao `init`
/// (a fila de amostras da captura). `start` e `stop` podem ser chamados de
/// qualquer lugar; as respostas chegam na thread principal.
final class VerticalRecorder {
    enum RecorderError: LocalizedError {
        case alreadyRecording
        case notRecording
        case cannotStart(String)
        case nothingRecorded

        var errorDescription: String? {
            switch self {
            case .alreadyRecording: "Já existe uma gravação em andamento."
            case .notRecording: "Não há gravação em andamento."
            case .cannotStart(let reason): "Não foi possível iniciar a gravação: \(reason)"
            case .nothingRecorded: "Nenhum quadro foi gravado."
            }
        }
    }

    private let queue: DispatchQueue
    private let renderer = FrameRenderer()

    // Estado abaixo: só na `queue`.
    private var writer: AVAssetWriter?
    private var videoInput: AVAssetWriterInput?
    private var audioInput: AVAssetWriterInput?
    private var adaptor: AVAssetWriterInputPixelBufferAdaptor?
    private var sessionStarted = false
    private var droppedFrames = 0

    init(queue: DispatchQueue) {
        self.queue = queue
    }

    func start(url: URL, audioSettings: [String: Any]?, completion: @escaping (Result<Void, Error>) -> Void) {
        queue.async { [self] in
            let result = Result { try beginWriting(to: url, audioSettings: audioSettings) }
            DispatchQueue.main.async { completion(result) }
        }
    }

    func stop(completion: @escaping (Result<URL, Error>) -> Void) {
        queue.async { [self] in
            finishWriting { result in
                DispatchQueue.main.async { completion(result) }
            }
        }
    }

    // MARK: - Amostras (na `queue`)

    func appendVideo(_ sample: CMSampleBuffer) {
        guard let writer, writer.status == .writing, let videoInput, let adaptor,
              let source = CMSampleBufferGetImageBuffer(sample) else { return }
        let time = CMSampleBufferGetPresentationTimeStamp(sample)

        if !sessionStarted {
            writer.startSession(atSourceTime: time)
            sessionStarted = true
        }
        guard videoInput.isReadyForMoreMediaData, let pool = adaptor.pixelBufferPool else {
            droppedFrames += 1
            return
        }

        var destination: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, pool, &destination)
        guard let destination, renderer.render(source, into: destination) else {
            droppedFrames += 1
            return
        }
        if !adaptor.append(destination, withPresentationTime: time) {
            let reason = writer.error?.localizedDescription ?? "desconhecido"
            Log.recording.error("Quadro rejeitado: \(reason, privacy: .public)")
        }
    }

    func appendAudio(_ sample: CMSampleBuffer) {
        // O áudio só entra depois do primeiro quadro de vídeo, que marca o início do arquivo.
        guard let writer, writer.status == .writing, sessionStarted,
              let audioInput, audioInput.isReadyForMoreMediaData else { return }
        audioInput.append(sample)
    }

    // MARK: - Ciclo de vida (na `queue`)

    private func beginWriting(to url: URL, audioSettings: [String: Any]?) throws {
        guard writer == nil else { throw RecorderError.alreadyRecording }

        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        writer.shouldOptimizeForNetworkUse = true

        let size = renderer.outputSize
        let videoSettings = Self.videoSettings(for: size)
        guard writer.canApply(outputSettings: videoSettings, forMediaType: .video) else {
            throw RecorderError.cannotStart("ajustes de vídeo não aceitos")
        }
        let videoInput = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
        videoInput.expectsMediaDataInRealTime = true
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: videoInput,
            sourcePixelBufferAttributes: Self.pixelBufferAttributes(for: size)
        )
        guard writer.canAdd(videoInput) else {
            throw RecorderError.cannotStart("faixa de vídeo não aceita")
        }
        writer.add(videoInput)

        var audioInput: AVAssetWriterInput?
        if let audioSettings, writer.canApply(outputSettings: audioSettings, forMediaType: .audio) {
            let input = AVAssetWriterInput(mediaType: .audio, outputSettings: audioSettings)
            input.expectsMediaDataInRealTime = true
            if writer.canAdd(input) {
                writer.add(input)
                audioInput = input
            }
        }

        guard writer.startWriting() else {
            throw RecorderError.cannotStart(writer.error?.localizedDescription ?? "erro desconhecido")
        }

        self.writer = writer
        self.videoInput = videoInput
        self.audioInput = audioInput
        self.adaptor = adaptor
        sessionStarted = false
        droppedFrames = 0
        Log.recording.notice("Gravando em \(url.lastPathComponent, privacy: .public), áudio: \(audioInput != nil)")
    }

    private func finishWriting(completion: @escaping (Result<URL, Error>) -> Void) {
        guard let writer else {
            completion(.failure(RecorderError.notRecording))
            return
        }
        let url = writer.outputURL
        let hadFrames = sessionStarted
        let dropped = droppedFrames
        let videoInput = videoInput
        let audioInput = audioInput

        // Solta as referências já: novas amostras passam a ser ignoradas.
        self.writer = nil
        self.videoInput = nil
        self.audioInput = nil
        self.adaptor = nil
        sessionStarted = false

        guard writer.status == .writing, hadFrames else {
            writer.cancelWriting()
            try? FileManager.default.removeItem(at: url)
            completion(.failure(writer.error ?? RecorderError.nothingRecorded))
            return
        }

        videoInput?.markAsFinished()
        audioInput?.markAsFinished()
        writer.finishWriting {
            if writer.status == .completed {
                Log.recording.notice("Gravação concluída, quadros descartados: \(dropped)")
                completion(.success(url))
            } else {
                completion(.failure(writer.error ?? RecorderError.nothingRecorded))
            }
        }
    }

    // MARK: - Ajustes

    private static func videoSettings(for size: CGSize) -> [String: Any] {
        [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: Int(size.width),
            AVVideoHeightKey: Int(size.height),
            AVVideoColorPropertiesKey: [
                AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
                AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
                AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2,
            ],
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: 12_000_000,
                AVVideoExpectedSourceFrameRateKey: 30,
                AVVideoMaxKeyFrameIntervalKey: 60,
                AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
            ],
        ]
    }

    private static func pixelBufferAttributes(for size: CGSize) -> [String: Any] {
        [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: Int(size.width),
            kCVPixelBufferHeightKey as String: Int(size.height),
            kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any](),
            kCVPixelBufferMetalCompatibilityKey as String: true,
        ]
    }
}
