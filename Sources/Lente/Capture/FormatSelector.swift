import AVFoundation

/// Resumo de um formato de câmera, independente do AVFoundation (fácil de testar).
struct FormatCandidate: Equatable {
    let width: Int
    let height: Int
    let maxFrameRate: Double
}

/// Escolhe o formato de câmera que rende o melhor vídeo vertical.
///
/// Critério, em ordem:
/// 1. formatos cujo recorte 9:16 já tem pelo menos 1080×1920 pixels — entre
///    eles, o menor, para não processar pixels que seriam jogados fora;
/// 2. se nenhum chega lá, o de maior recorte;
/// 3. taxa de quadros máxima mais próxima de 30 fps;
/// 4. menor quadro total.
enum FormatSelector {
    static let preferredFrameRate = 30.0
    static let minimumFrameRate = 24.0

    static var targetPixels: Int {
        Int(VerticalCrop.outputSize.width) * Int(VerticalCrop.outputSize.height)
    }

    static func bestIndex(among candidates: [FormatCandidate]) -> Int? {
        guard !candidates.isEmpty else { return nil }
        let smooth = candidates.indices.filter { candidates[$0].maxFrameRate >= minimumFrameRate }
        let pool = smooth.isEmpty ? Array(candidates.indices) : smooth
        return pool.min { sortKey(candidates[$0]) < sortKey(candidates[$1]) }
    }

    static func bestFormat(for device: AVCaptureDevice) -> AVCaptureDevice.Format? {
        let formats = device.formats
        let candidates = formats.map(candidate(for:))
        return bestIndex(among: candidates).map { formats[$0] }
    }

    static func candidate(for format: AVCaptureDevice.Format) -> FormatCandidate {
        let dimensions = CMVideoFormatDescriptionGetDimensions(format.formatDescription)
        let maxRate = format.videoSupportedFrameRateRanges.map(\.maxFrameRate).max() ?? 0
        return FormatCandidate(
            width: Int(dimensions.width),
            height: Int(dimensions.height),
            maxFrameRate: maxRate
        )
    }

    /// Chave de ordenação: quanto menor, melhor.
    private static func sortKey(_ candidate: FormatCandidate) -> (Int, Int, Double, Int) {
        let cropPixels = VerticalCrop.cropPixelCount(
            sourceWidth: candidate.width, sourceHeight: candidate.height
        )
        let reachesTarget = cropPixels >= targetPixels
        return (
            reachesTarget ? 0 : 1,
            reachesTarget ? cropPixels : -cropPixels,
            abs(candidate.maxFrameRate - preferredFrameRate),
            candidate.width * candidate.height
        )
    }
}
