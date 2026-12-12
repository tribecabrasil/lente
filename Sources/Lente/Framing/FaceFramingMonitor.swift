import AVFoundation
import Vision

/// Procura o rosto nos quadros da câmera e informa duas coisas:
/// o sinal de enquadramento (usado durante a gravação) e o relatório da
/// preparação (ângulo, distância, posição, cabeça e luz).
///
/// A análise roda em fila própria, algumas vezes por segundo, para não
/// atrasar a gravação.
final class FaceFramingMonitor {
    /// Chamados na thread principal, só quando há mudança visível.
    var onReading: ((FramingReading) -> Void)?
    var onCoachReport: ((CoachReport) -> Void)?

    private let visionQueue = DispatchQueue(label: "lente.enquadramento.vision", qos: .utility)
    private let gate = BusyGate()
    /// Intervalo mínimo entre análises, em segundos (cerca de 8 por segundo).
    private let interval: CFTimeInterval = 0.12
    /// Só na fila de amostras.
    private var lastSubmission: CFTimeInterval = 0

    // Estado abaixo: só na `visionQueue`.
    private let request = VNDetectFaceRectanglesRequest()
    private let evaluator = FramingEvaluator()
    private let coach = SetupCoach()
    private var statusStabilizer = FramingStabilizer()
    private var checksStabilizer = Stabilizer<[CoachCheck]>(initial: CoachReport.waiting.checks)
    private var smoother = FaceSampleSmoother()
    private var screenAngleSensor: LidAngleSensor?
    private var lastReading: FramingReading?
    private var lastReport: CoachReport?
    /// Leituras iguais seguidas para um ponto da preparação mudar de estado.
    private let coachConfirmations = 3

    /// Recebe cada quadro da câmera (na fila de amostras) e decide se o analisa.
    func consider(_ sample: CMSampleBuffer) {
        let now = CACurrentMediaTime()
        guard now - lastSubmission >= interval,
              let buffer = CMSampleBufferGetImageBuffer(sample),
              gate.tryEnter() else { return }
        lastSubmission = now

        visionQueue.async { [weak self, gate] in
            defer { gate.leave() }
            self?.analyze(buffer)
        }
    }

    /// Esquece o histórico e troca a fonte do ângulo da tela; use ao trocar de câmera.
    /// - Parameter screenAngleSensor: o sensor da tela quando a câmera é a do
    ///   Mac; `nil` para câmeras que não ficam na tela (iPhone, externas).
    func reset(screenAngleSensor: LidAngleSensor?) {
        visionQueue.async { [weak self] in
            guard let self else { return }
            self.screenAngleSensor = screenAngleSensor
            statusStabilizer.reset()
            checksStabilizer.reset(to: CoachReport.waiting.checks)
            smoother.reset()
            lastReading = nil
            lastReport = nil
        }
    }

    // MARK: - Análise (na `visionQueue`)

    private func analyze(_ buffer: CVPixelBuffer) {
        let handler = VNImageRequestHandler(cvPixelBuffer: buffer, orientation: .up, options: [:])
        do {
            try handler.perform([request])
        } catch {
            Log.framing.error("Detecção falhou: \(error.localizedDescription, privacy: .public)")
            return
        }

        let measured = largestFace(in: request.results ?? []).map { measure($0, in: buffer) }
        let rawStatus = evaluator.status(for: measured?.rect, wasGood: statusStabilizer.current.isGood)
        let status = statusStabilizer.feed(rawStatus)
        let faceLost = status == .searching

        // Enquanto o rosto some por um instante, vale a última medida suavizada.
        let sample = faceLost ? nil : smoother.feed(measured)
        if faceLost { smoother.reset() }

        publish(FramingReading(status: status, face: sample?.rect))
        publishCoachReport(for: sample)
    }

    private func measure(_ observation: VNFaceObservation, in buffer: CVPixelBuffer) -> FaceSample {
        FaceSample(
            rect: VerticalCrop.normalizedInCrop(
                visionRect: observation.boundingBox,
                sourceWidth: CVPixelBufferGetWidth(buffer),
                sourceHeight: CVPixelBufferGetHeight(buffer)
            ),
            roll: degrees(observation.roll),
            yaw: degrees(observation.yaw),
            pitch: degrees(observation.pitch),
            light: LightMeter.measure(buffer, faceInVisionSpace: observation.boundingBox)
        )
    }

    private func degrees(_ radians: NSNumber?) -> Double? {
        radians.map { $0.doubleValue * 180 / .pi }
    }

    /// Com mais de uma pessoa no quadro, vale o rosto maior (o mais próximo).
    private func largestFace(in observations: [VNFaceObservation]) -> VNFaceObservation? {
        observations.max { first, second in
            first.boundingBox.width * first.boundingBox.height
                < second.boundingBox.width * second.boundingBox.height
        }
    }

    private func publish(_ reading: FramingReading) {
        guard reading.differsVisibly(from: lastReading) else { return }
        lastReading = reading
        DispatchQueue.main.async { [weak self] in
            self?.onReading?(reading)
        }
    }

    private func publishCoachReport(for sample: FaceSample?) {
        let screenAngle = screenAngleSensor?.read()
        let raw = coach.checks(for: sample, screenAngle: screenAngle, previous: checksStabilizer.current)
        let checks = checksStabilizer.feed(raw, confirmations: coachConfirmations)
        let report = CoachReport(
            checks: checks,
            hasFace: sample != nil,
            screenAngle: screenAngle.map { Int($0.rounded()) }
        )
        guard report != lastReport else { return }
        lastReport = report
        DispatchQueue.main.async { [weak self] in
            self?.onCoachReport?(report)
        }
    }
}

/// Garante uma análise por vez: quadros que chegam durante uma análise são ignorados.
private final class BusyGate: @unchecked Sendable {
    private let lock = NSLock()
    private var busy = false

    func tryEnter() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard !busy else { return false }
        busy = true
        return true
    }

    func leave() {
        lock.lock()
        busy = false
        lock.unlock()
    }
}
