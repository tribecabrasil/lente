import AVFoundation
import CoreImage
import CoreVideo
import XCTest

/// Fábrica de quadros e áudio sintéticos para os testes de gravação.
enum SyntheticMedia {
    struct Pixel {
        let red: Int
        let green: Int
        let blue: Int
    }

    enum MediaError: Error {
        case cannotCreateBuffer(OSStatus)
    }

    static let aacSettings: [String: Any] = [
        AVFormatIDKey: kAudioFormatMPEG4AAC,
        AVSampleRateKey: 48_000,
        AVNumberOfChannelsKey: 1,
        AVEncoderBitRateKey: 96_000,
    ]

    // MARK: - Vídeo

    static func emptyFrame(width: Int, height: Int) throws -> CVPixelBuffer {
        let attributes: [String: Any] = [
            kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any](),
            kCVPixelBufferMetalCompatibilityKey as String: true,
        ]
        var buffer: CVPixelBuffer?
        let status = CVPixelBufferCreate(
            nil, width, height, kCVPixelFormatType_32BGRA, attributes as CFDictionary, &buffer
        )
        guard status == kCVReturnSuccess, let buffer else { throw MediaError.cannotCreateBuffer(status) }
        return buffer
    }

    /// Três faixas verticais iguais: vermelho, verde, azul. A metade de cima da
    /// faixa verde é clara (verde 255) e a de baixo é escura (verde 90).
    static func bandedFrame(width: Int, height: Int) throws -> CVPixelBuffer {
        let buffer = try emptyFrame(width: width, height: height)
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }

        let base = CVPixelBufferGetBaseAddress(buffer)!.assumingMemoryBound(to: UInt8.self)
        let bytesPerRow = CVPixelBufferGetBytesPerRow(buffer)
        for y in 0..<height {
            let row = base + y * bytesPerRow
            for x in 0..<width {
                let band = x * 3 / width
                let green: UInt8 = y < height / 2 ? 255 : 90
                let pixel = row + x * 4 // ordem dos bytes: B, G, R, A
                pixel[0] = band == 2 ? 255 : 0
                pixel[1] = band == 1 ? green : 0
                pixel[2] = band == 0 ? 255 : 0
                pixel[3] = 255
            }
        }
        return buffer
    }

    /// Quadro cinza uniforme, com retângulos pintados por cima.
    /// - Parameters:
    ///   - gray: brilho do fundo, de 0 a 1.
    ///   - patches: retângulos em pixels (linha 0 no topo) e o brilho de cada um.
    static func grayFrame(
        width: Int, height: Int, gray: Double, patches: [(rect: CGRect, gray: Double)] = []
    ) throws -> CVPixelBuffer {
        let buffer = try emptyFrame(width: width, height: height)
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }

        let base = CVPixelBufferGetBaseAddress(buffer)!.assumingMemoryBound(to: UInt8.self)
        let bytesPerRow = CVPixelBufferGetBytesPerRow(buffer)
        for y in 0..<height {
            let row = base + y * bytesPerRow
            for x in 0..<width {
                let point = CGPoint(x: x, y: y)
                let level = patches.last { $0.rect.contains(point) }?.gray ?? gray
                let value = UInt8((level * 255).rounded())
                let pixel = row + x * 4
                pixel[0] = value
                pixel[1] = value
                pixel[2] = value
                pixel[3] = 255
            }
        }
        return buffer
    }

    /// Um JPEG pequeno de verdade, para testar o envio de quadros.
    static func jpeg() throws -> Data {
        let frame = try bandedFrame(width: 90, height: 160)
        let image = CIImage(cvPixelBuffer: frame)
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        guard let data = CIContext().jpegRepresentation(of: image, colorSpace: space) else {
            throw MediaError.cannotCreateBuffer(-1)
        }
        return data
    }

    static func pixel(in buffer: CVPixelBuffer, x: Int, y: Int) -> Pixel {
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        let base = CVPixelBufferGetBaseAddress(buffer)!.assumingMemoryBound(to: UInt8.self)
        let pixel = base + y * CVPixelBufferGetBytesPerRow(buffer) + x * 4
        return Pixel(red: Int(pixel[2]), green: Int(pixel[1]), blue: Int(pixel[0]))
    }

    static func videoSample(_ buffer: CVPixelBuffer, at time: CMTime) throws -> CMSampleBuffer {
        var format: CMVideoFormatDescription?
        var status = CMVideoFormatDescriptionCreateForImageBuffer(
            allocator: nil, imageBuffer: buffer, formatDescriptionOut: &format
        )
        guard status == noErr, let format else { throw MediaError.cannotCreateBuffer(status) }

        var timing = CMSampleTimingInfo(
            duration: CMTime(value: 1, timescale: 30), presentationTimeStamp: time, decodeTimeStamp: .invalid
        )
        var sample: CMSampleBuffer?
        status = CMSampleBufferCreateReadyWithImageBuffer(
            allocator: nil, imageBuffer: buffer, formatDescription: format,
            sampleTiming: &timing, sampleBufferOut: &sample
        )
        guard status == noErr, let sample else { throw MediaError.cannotCreateBuffer(status) }
        return sample
    }

    // MARK: - Áudio

    /// Trecho de tom de 440 Hz, mono, 48 kHz, PCM de 16 bits.
    static func audioSample(at time: CMTime, duration: Double) throws -> CMSampleBuffer {
        let sampleRate = 48_000.0
        let frames = Int(sampleRate * duration)
        var description = AudioStreamBasicDescription(
            mSampleRate: sampleRate,
            mFormatID: kAudioFormatLinearPCM,
            mFormatFlags: kLinearPCMFormatFlagIsSignedInteger | kLinearPCMFormatFlagIsPacked,
            mBytesPerPacket: 2, mFramesPerPacket: 1, mBytesPerFrame: 2,
            mChannelsPerFrame: 1, mBitsPerChannel: 16, mReserved: 0
        )
        var format: CMAudioFormatDescription?
        var status = CMAudioFormatDescriptionCreate(
            allocator: nil, asbd: &description, layoutSize: 0, layout: nil,
            magicCookieSize: 0, magicCookie: nil, extensions: nil, formatDescriptionOut: &format
        )
        guard status == noErr, let format else { throw MediaError.cannotCreateBuffer(status) }

        let firstFrame = time.seconds * sampleRate
        let samples: [Int16] = (0..<frames).map { index in
            Int16(sin((firstFrame + Double(index)) * 2 * .pi * 440 / sampleRate) * 8_000)
        }
        let byteCount = frames * 2

        var block: CMBlockBuffer?
        status = CMBlockBufferCreateWithMemoryBlock(
            allocator: nil, memoryBlock: nil, blockLength: byteCount, blockAllocator: nil,
            customBlockSource: nil, offsetToData: 0, dataLength: byteCount, flags: 0, blockBufferOut: &block
        )
        guard status == noErr, let block else { throw MediaError.cannotCreateBuffer(status) }
        status = samples.withUnsafeBytes { bytes in
            CMBlockBufferReplaceDataBytes(
                with: bytes.baseAddress!, blockBuffer: block, offsetIntoDestination: 0, dataLength: byteCount
            )
        }
        guard status == noErr else { throw MediaError.cannotCreateBuffer(status) }

        var sample: CMSampleBuffer?
        status = CMAudioSampleBufferCreateReadyWithPacketDescriptions(
            allocator: nil, dataBuffer: block, formatDescription: format, sampleCount: frames,
            presentationTimeStamp: time, packetDescriptions: nil, sampleBufferOut: &sample
        )
        guard status == noErr, let sample else { throw MediaError.cannotCreateBuffer(status) }
        return sample
    }
}
