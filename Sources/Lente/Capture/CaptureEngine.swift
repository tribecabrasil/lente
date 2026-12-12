import AVFoundation

/// Dona da AVCaptureSession: liga a câmera e o microfone escolhidos e entrega
/// as amostras cruas de vídeo e áudio. Não mostra imagem nenhuma.
final class CaptureEngine: NSObject {
    enum State: Equatable {
        case stopped
        case running(cameraID: String, hasAudio: Bool)
        case failed(String)
    }

    let session = AVCaptureSession()

    /// Fila serial única para vídeo e áudio. O gravador roda nela e, por isso,
    /// dispensa travas.
    let sampleQueue = DispatchQueue(label: "lente.captura.amostras", qos: .userInitiated)

    /// Chamados na `sampleQueue`. Defina antes de `apply`.
    var onVideoSample: ((CMSampleBuffer) -> Void)?
    var onAudioSample: ((CMSampleBuffer) -> Void)?

    /// Chamado na thread principal.
    var onStateChange: ((State) -> Void)?

    /// Ajustes de áudio recomendados para o gravador. Lido na thread principal.
    private(set) var writerAudioSettings: [String: Any]?

    private let sessionQueue = DispatchQueue(label: "lente.captura.sessao", qos: .userInitiated)
    private let videoOutput = AVCaptureVideoDataOutput()
    private let audioOutput = AVCaptureAudioDataOutput()
    private var videoInput: AVCaptureDeviceInput?
    private var audioInput: AVCaptureDeviceInput?
    private var outputsAttached = false
    private var runtimeErrorObserver: NSObjectProtocol?
    /// Só na `sampleQueue`: registra no log o tamanho do primeiro quadro recebido.
    private var shouldLogFrameSize = false

    override init() {
        super.init()
        runtimeErrorObserver = NotificationCenter.default.addObserver(
            forName: AVCaptureSession.runtimeErrorNotification, object: session, queue: nil
        ) { [weak self] note in
            let error = note.userInfo?[AVCaptureSessionErrorKey] as? NSError
            let message = error?.localizedDescription ?? "A câmera parou de responder."
            Log.capture.error("Erro na sessão: \(message, privacy: .public)")
            self?.publish(.failed(message), audioSettings: nil)
        }
    }

    deinit {
        if let runtimeErrorObserver {
            NotificationCenter.default.removeObserver(runtimeErrorObserver)
        }
    }

    /// Troca a câmera e o microfone e (re)inicia a captura. Assíncrono.
    func apply(cameraID: String?, microphoneID: String?, useMicrophone: Bool) {
        sessionQueue.async { [self] in
            configure(cameraID: cameraID, microphoneID: microphoneID, useMicrophone: useMicrophone)
        }
    }

    func stop() {
        sessionQueue.async { [self] in
            if session.isRunning { session.stopRunning() }
            publish(.stopped, audioSettings: nil)
        }
    }

    // MARK: - Configuração (sempre na sessionQueue)

    private func configure(cameraID: String?, microphoneID: String?, useMicrophone: Bool) {
        if session.isRunning { session.stopRunning() }

        let camera = CameraCatalog.camera(id: cameraID) ?? CameraCatalog.defaultCamera()
        let microphone = useMicrophone
            ? CameraCatalog.microphone(id: microphoneID) ?? CameraCatalog.defaultMicrophone()
            : nil

        session.beginConfiguration()
        detachInputs()
        attachOutputsIfNeeded()

        var failure: String?
        if let camera {
            failure = attachCamera(camera)
        } else {
            failure = "Nenhuma câmera encontrada."
        }
        if let microphone { attachMicrophone(microphone) }

        // No macOS a sessão pode trocar o formato ao iniciar; manter o
        // dispositivo travado até depois de startRunning preserva a escolha.
        let lockedCamera = failure == nil ? camera.flatMap(selectBestFormat(on:)) : nil
        session.commitConfiguration()
        disableMirroring()

        if let failure {
            publish(.failed(failure), audioSettings: nil)
            return
        }

        sampleQueue.async { [self] in shouldLogFrameSize = true }
        session.startRunning()
        lockedCamera?.unlockForConfiguration()

        guard session.isRunning, let camera else {
            publish(.failed("Não foi possível iniciar a câmera."), audioSettings: nil)
            return
        }
        let hasAudio = audioInput != nil
        let audioSettings = hasAudio
            ? audioOutput.recommendedAudioSettingsForAssetWriter(writingTo: .mp4)
            : nil
        Log.capture.notice("Câmera ativa: \(camera.localizedName, privacy: .public), áudio: \(hasAudio)")
        publish(.running(cameraID: camera.uniqueID, hasAudio: hasAudio), audioSettings: audioSettings)
    }

    private func detachInputs() {
        if let videoInput { session.removeInput(videoInput) }
        if let audioInput { session.removeInput(audioInput) }
        videoInput = nil
        audioInput = nil
    }

    private func attachOutputsIfNeeded() {
        guard !outputsAttached else { return }
        videoOutput.videoSettings = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
        ]
        videoOutput.alwaysDiscardsLateVideoFrames = true
        videoOutput.setSampleBufferDelegate(self, queue: sampleQueue)
        audioOutput.setSampleBufferDelegate(self, queue: sampleQueue)
        if session.canAddOutput(videoOutput) { session.addOutput(videoOutput) }
        if session.canAddOutput(audioOutput) { session.addOutput(audioOutput) }
        outputsAttached = true
    }

    /// Retorna a mensagem de erro, ou `nil` se deu certo.
    private func attachCamera(_ device: AVCaptureDevice) -> String? {
        do {
            let input = try AVCaptureDeviceInput(device: device)
            guard session.canAddInput(input) else {
                return "A câmera \(device.localizedName) não pôde ser usada."
            }
            session.addInput(input)
            videoInput = input
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    /// Sem microfone a gravação continua, só que sem som.
    private func attachMicrophone(_ device: AVCaptureDevice) {
        do {
            let input = try AVCaptureDeviceInput(device: device)
            guard session.canAddInput(input) else { return }
            session.addInput(input)
            audioInput = input
        } catch {
            Log.capture.error("Microfone indisponível: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Aplica o melhor formato vertical e devolve o dispositivo ainda travado.
    private func selectBestFormat(on device: AVCaptureDevice) -> AVCaptureDevice? {
        guard let format = FormatSelector.bestFormat(for: device) else { return nil }
        do {
            try device.lockForConfiguration()
            device.activeFormat = format
            return device
        } catch {
            Log.capture.error("Formato não aplicado: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    /// O vídeo gravado nunca é espelhado: é a imagem que o público vê.
    private func disableMirroring() {
        guard let connection = videoOutput.connection(with: .video),
              connection.isVideoMirroringSupported else { return }
        connection.automaticallyAdjustsVideoMirroring = false
        connection.isVideoMirrored = false
    }

    private func publish(_ state: State, audioSettings: [String: Any]?) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            writerAudioSettings = audioSettings
            onStateChange?(state)
        }
    }
}

// MARK: - Amostras (sempre na sampleQueue)

extension CaptureEngine: AVCaptureVideoDataOutputSampleBufferDelegate, AVCaptureAudioDataOutputSampleBufferDelegate {
    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        if output === videoOutput {
            logFrameSizeOnce(sampleBuffer)
            onVideoSample?(sampleBuffer)
        } else {
            onAudioSample?(sampleBuffer)
        }
    }

    private func logFrameSizeOnce(_ sampleBuffer: CMSampleBuffer) {
        guard shouldLogFrameSize, let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        shouldLogFrameSize = false
        let width = CVPixelBufferGetWidth(buffer)
        let height = CVPixelBufferGetHeight(buffer)
        let crop = VerticalCrop.cropRect(sourceWidth: width, sourceHeight: height)
        Log.capture.notice(
            "Quadro \(width)x\(height), recorte vertical \(Int(crop.width))x\(Int(crop.height))"
        )
    }
}
