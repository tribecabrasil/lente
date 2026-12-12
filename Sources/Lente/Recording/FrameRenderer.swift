import CoreImage
import CoreImage.CIFilterBuiltins
import CoreVideo
import Metal

/// Recorta o centro 9:16 de um quadro da câmera e o escala para o tamanho do vídeo final.
final class FrameRenderer {
    let outputSize: CGSize

    private let context: CIContext
    private let colorSpace: CGColorSpace
    private let scaler = CIFilter.lanczosScaleTransform()

    init(outputSize: CGSize = VerticalCrop.outputSize) {
        self.outputSize = outputSize
        colorSpace = CGColorSpace(name: CGColorSpace.itur_709) ?? CGColorSpaceCreateDeviceRGB()
        let options: [CIContextOption: Any] = [.cacheIntermediates: false]
        if let device = MTLCreateSystemDefaultDevice() {
            context = CIContext(mtlDevice: device, options: options)
        } else {
            context = CIContext(options: options)
        }
    }

    /// Desenha `source` recortado e escalado dentro de `destination`.
    /// - Returns: `false` se o quadro de origem não puder ser usado.
    @discardableResult
    func render(_ source: CVPixelBuffer, into destination: CVPixelBuffer) -> Bool {
        let crop = VerticalCrop.cropRect(
            sourceWidth: CVPixelBufferGetWidth(source),
            sourceHeight: CVPixelBufferGetHeight(source)
        )
        guard crop.width > 0, crop.height > 0 else { return false }

        let bounds = CGRect(origin: .zero, size: outputSize)
        let cropped = CIImage(cvPixelBuffer: source)
            .cropped(to: crop)
            .transformed(by: CGAffineTransform(translationX: -crop.minX, y: -crop.minY))
        let image = scaled(cropped, from: crop.size).cropped(to: bounds)

        tagAsRec709(destination)
        context.render(image, to: destination, bounds: bounds, colorSpace: colorSpace)
        return true
    }

    /// Escala com Lanczos (mais nítido que o bilinear, sobretudo ao ampliar).
    private func scaled(_ image: CIImage, from size: CGSize) -> CIImage {
        let verticalScale = outputSize.height / size.height
        let horizontalScale = outputSize.width / size.width
        guard abs(verticalScale - 1) > 0.001 || abs(horizontalScale - 1) > 0.001 else {
            return image
        }
        // Estender as bordas evita uma moldura escura nos cantos após o filtro.
        scaler.inputImage = image.clampedToExtent()
        scaler.scale = Float(verticalScale)
        scaler.aspectRatio = Float(horizontalScale / verticalScale)
        return scaler.outputImage ?? image
    }

    private func tagAsRec709(_ buffer: CVPixelBuffer) {
        CVBufferSetAttachment(
            buffer, kCVImageBufferColorPrimariesKey, kCVImageBufferColorPrimaries_ITU_R_709_2, .shouldPropagate
        )
        CVBufferSetAttachment(
            buffer, kCVImageBufferTransferFunctionKey, kCVImageBufferTransferFunction_ITU_R_709_2, .shouldPropagate
        )
        CVBufferSetAttachment(
            buffer, kCVImageBufferYCbCrMatrixKey, kCVImageBufferYCbCrMatrix_ITU_R_709_2, .shouldPropagate
        )
    }
}
