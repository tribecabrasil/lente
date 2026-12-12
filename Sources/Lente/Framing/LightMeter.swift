import CoreGraphics
import CoreVideo

/// Mede o brilho do rosto e do fundo direto nos pixels do quadro.
enum LightMeter {
    /// - Parameters:
    ///   - buffer: quadro da câmera (4:2:0 biplanar ou BGRA).
    ///   - face: retângulo do rosto como a Vision devolve — normalizado no
    ///     quadro inteiro, com origem no canto inferior esquerdo.
    /// - Returns: `nil` se o formato não é suportado ou o rosto está fora do recorte.
    static func measure(_ buffer: CVPixelBuffer, faceInVisionSpace face: CGRect) -> LightReading? {
        let width = CVPixelBufferGetWidth(buffer)
        let height = CVPixelBufferGetHeight(buffer)
        guard width > 0, height > 0 else { return nil }

        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let luma = LumaReader(buffer) else { return nil }

        // Regiões em pixels, com a linha 0 no topo da imagem.
        let crop = VerticalCrop.cropRect(sourceWidth: width, sourceHeight: height)
        let box = CGRect(
            x: face.minX * CGFloat(width),
            y: (1 - face.maxY) * CGFloat(height),
            width: face.width * CGFloat(width),
            height: face.height * CGFloat(height)
        )
        // Miolo do rosto: sem cabelo, orelhas e fundo.
        let core = box.insetBy(dx: box.width * 0.2, dy: box.height * 0.15)

        var faceSum = Mean(), leftSum = Mean(), rightSum = Mean(), backgroundSum = Mean()
        let step = max(1, width / 120)
        let rows = stride(from: Int(crop.minY), to: Int(crop.maxY), by: step)
        let columns = stride(from: Int(crop.minX), to: Int(crop.maxX), by: step)

        for y in rows {
            let pointY = CGFloat(y)
            let inCoreRows = pointY >= core.minY && pointY < core.maxY
            let inBoxRows = pointY >= box.minY && pointY < box.maxY
            // O fundo conta só acima do queixo: abaixo dele vem a roupa.
            let aboveChin = pointY < box.maxY
            for x in columns {
                let pointX = CGFloat(x)
                let value = luma.value(x: x, y: y)
                if inCoreRows, pointX >= core.minX, pointX < core.maxX {
                    faceSum.add(value)
                    if pointX < core.midX { leftSum.add(value) } else { rightSum.add(value) }
                } else if aboveChin, !(inBoxRows && pointX >= box.minX && pointX < box.maxX) {
                    backgroundSum.add(value)
                }
            }
        }

        guard let faceLight = faceSum.value, let left = leftSum.value, let right = rightSum.value else {
            return nil
        }
        return LightReading(
            face: faceLight,
            background: backgroundSum.value ?? faceLight,
            sideDifference: abs(left - right)
        )
    }

    private struct Mean {
        private var total = 0.0
        private var count = 0

        mutating func add(_ value: Double) {
            total += value
            count += 1
        }

        var value: Double? { count > 0 ? total / Double(count) : nil }
    }
}

/// Lê a luminância (0...1) de um pixel. O buffer precisa estar travado para leitura.
private struct LumaReader {
    private enum Layout {
        /// Plano Y de um quadro 4:2:0; `videoRange` usa 16...235 em vez de 0...255.
        case planar(videoRange: Bool)
        case bgra
    }

    private let base: UnsafePointer<UInt8>
    private let bytesPerRow: Int
    private let layout: Layout

    init?(_ buffer: CVPixelBuffer) {
        switch CVPixelBufferGetPixelFormatType(buffer) {
        case kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange:
            layout = .planar(videoRange: true)
        case kCVPixelFormatType_420YpCbCr8BiPlanarFullRange:
            layout = .planar(videoRange: false)
        case kCVPixelFormatType_32BGRA:
            layout = .bgra
        default:
            return nil
        }
        let address: UnsafeMutableRawPointer?
        if case .bgra = layout {
            address = CVPixelBufferGetBaseAddress(buffer)
            bytesPerRow = CVPixelBufferGetBytesPerRow(buffer)
        } else {
            address = CVPixelBufferGetBaseAddressOfPlane(buffer, 0)
            bytesPerRow = CVPixelBufferGetBytesPerRowOfPlane(buffer, 0)
        }
        guard let address else { return nil }
        base = UnsafePointer(address.assumingMemoryBound(to: UInt8.self))
    }

    func value(x: Int, y: Int) -> Double {
        switch layout {
        case .planar(let videoRange):
            let raw = Double(base[y * bytesPerRow + x])
            let normalized = videoRange ? (raw - 16) / 219 : raw / 255
            return min(max(normalized, 0), 1)
        case .bgra:
            let pixel = base + y * bytesPerRow + x * 4
            let blue = Double(pixel[0]), green = Double(pixel[1]), red = Double(pixel[2])
            return (0.0722 * blue + 0.7152 * green + 0.2126 * red) / 255
        }
    }
}
