import CoreGraphics

/// Geometria do recorte vertical 9:16 dentro de um quadro de câmera qualquer.
///
/// As câmeras entregam quadros em vários formatos (16:9, 4:3, 9:16 nativo...).
/// O vídeo final é sempre o maior retângulo 9:16 centralizado no quadro,
/// escalado para `outputSize`.
enum VerticalCrop {
    /// Proporção largura / altura do vídeo final.
    static let aspect: CGFloat = 9.0 / 16.0

    /// Tamanho do vídeo gravado, em pixels.
    static let outputSize = CGSize(width: 1080, height: 1920)

    /// Maior retângulo 9:16 centralizado no quadro, em pixels, com dimensões pares.
    ///
    /// Como o recorte é centralizado, o mesmo retângulo vale para sistemas de
    /// coordenadas com origem em cima (pixels) ou embaixo (Core Image).
    static func cropRect(sourceWidth: Int, sourceHeight: Int) -> CGRect {
        guard sourceWidth > 0, sourceHeight > 0 else { return .zero }
        let width = CGFloat(sourceWidth)
        let height = CGFloat(sourceHeight)

        var cropWidth: CGFloat
        var cropHeight: CGFloat
        if width / height > aspect {
            // Quadro mais largo que 9:16: usa a altura inteira e corta as laterais.
            cropHeight = height
            cropWidth = height * aspect
        } else {
            // Quadro já vertical (ou mais estreito): usa a largura inteira.
            cropWidth = width
            cropHeight = width / aspect
        }
        cropWidth = evenFloor(cropWidth)
        cropHeight = evenFloor(cropHeight)

        let originX = ((width - cropWidth) / 2).rounded(.down)
        let originY = ((height - cropHeight) / 2).rounded(.down)
        return CGRect(x: originX, y: originY, width: cropWidth, height: cropHeight)
    }

    /// Quantos pixels da câmera entram no vídeo final. Serve para comparar formatos.
    static func cropPixelCount(sourceWidth: Int, sourceHeight: Int) -> Int {
        let rect = cropRect(sourceWidth: sourceWidth, sourceHeight: sourceHeight)
        return Int(rect.width) * Int(rect.height)
    }

    /// Converte um retângulo da Vision para o espaço do recorte vertical.
    ///
    /// - Parameter visionRect: normalizado em relação ao quadro inteiro, com
    ///   origem no canto inferior esquerdo (convenção da Vision).
    /// - Returns: retângulo normalizado em relação ao recorte, com origem no
    ///   canto superior esquerdo. Pode sair de 0...1 se o rosto estiver fora do recorte.
    static func normalizedInCrop(visionRect: CGRect, sourceWidth: Int, sourceHeight: Int) -> CGRect {
        let crop = cropRect(sourceWidth: sourceWidth, sourceHeight: sourceHeight)
        guard crop.width > 0, crop.height > 0 else { return .zero }
        let width = CGFloat(sourceWidth)
        let height = CGFloat(sourceHeight)

        let pixelX = visionRect.minX * width
        let pixelTop = (1 - visionRect.maxY) * height
        let pixelWidth = visionRect.width * width
        let pixelHeight = visionRect.height * height

        return CGRect(
            x: (pixelX - crop.minX) / crop.width,
            y: (pixelTop - crop.minY) / crop.height,
            width: pixelWidth / crop.width,
            height: pixelHeight / crop.height
        )
    }

    /// Converte um retângulo normalizado (origem em cima à esquerda) para pontos dentro de `bounds`.
    static func denormalize(_ rect: CGRect, in bounds: CGRect) -> CGRect {
        CGRect(
            x: bounds.minX + rect.minX * bounds.width,
            y: bounds.minY + rect.minY * bounds.height,
            width: rect.width * bounds.width,
            height: rect.height * bounds.height
        )
    }

    private static func evenFloor(_ value: CGFloat) -> CGFloat {
        (value / 2).rounded(.down) * 2
    }
}
