import AVFoundation
import CoreImage

/// Transforma quadros da câmera em JPEGs pequenos para o monitor no iPhone:
/// o mesmo recorte vertical do vídeo, reduzido, algumas vezes por segundo.
/// Fica desligado até alguém ligar o monitor, e não toca na gravação.
final class MonitorFrameEncoder {
    /// Tamanho da imagem enviada ao iPhone, em pixels.
    static let outputSize = CGSize(width: 540, height: 960)

    /// Chamado numa fila própria a cada JPEG novo.
    var onFrame: ((Data) -> Void)?

    var isEnabled: Bool {
        get { enabled.value }
        set { enabled.value = newValue }
    }

    private let enabled = Locked(false)
    private let busy = Locked(false)
    private let queue = DispatchQueue(label: "lente.monitor.codificador", qos: .utility)
    private let context = CIContext(options: [.cacheIntermediates: false])
    private let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
    /// Intervalo mínimo entre quadros (cerca de 12 por segundo).
    private let interval: CFTimeInterval = 0.08
    private let quality: CGFloat = 0.6
    /// Só na fila de amostras.
    private var lastSubmission: CFTimeInterval = 0

    /// Recebe cada quadro da câmera (na fila de amostras) e decide se o codifica.
    func consider(_ sample: CMSampleBuffer) {
        guard isEnabled else { return }
        let now = CACurrentMediaTime()
        guard now - lastSubmission >= interval,
              let buffer = CMSampleBufferGetImageBuffer(sample),
              beginEncoding() else { return }
        lastSubmission = now

        queue.async { [weak self] in
            guard let self else { return }
            defer { busy.value = false }
            if let jpeg = encode(buffer) { onFrame?(jpeg) }
        }
    }

    /// Recorta o centro 9:16, reduz e comprime em JPEG.
    func encode(_ buffer: CVPixelBuffer) -> Data? {
        let crop = VerticalCrop.cropRect(
            sourceWidth: CVPixelBufferGetWidth(buffer),
            sourceHeight: CVPixelBufferGetHeight(buffer)
        )
        guard crop.width > 0, crop.height > 0 else { return nil }

        let size = Self.outputSize
        let image = CIImage(cvPixelBuffer: buffer)
            .cropped(to: crop)
            .transformed(by: CGAffineTransform(translationX: -crop.minX, y: -crop.minY))
            .transformed(by: CGAffineTransform(scaleX: size.width / crop.width, y: size.height / crop.height))
            .cropped(to: CGRect(origin: .zero, size: size))

        let options: [CIImageRepresentationOption: Any] = [
            CIImageRepresentationOption(rawValue: kCGImageDestinationLossyCompressionQuality as String): quality,
        ]
        return context.jpegRepresentation(of: image, colorSpace: colorSpace, options: options)
    }

    /// Só um quadro é codificado por vez; os que chegam nesse meio-tempo são pulados.
    private func beginEncoding() -> Bool {
        busy.withLock { isBusy in
            guard !isBusy else { return false }
            isBusy = true
            return true
        }
    }
}
