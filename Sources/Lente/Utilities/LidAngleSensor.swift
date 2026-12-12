import Foundation
import IOKit.hid

/// Lê o ângulo de abertura da tela nos MacBooks que têm esse sensor.
///
/// 90° é a tela reta, na vertical; valores maiores são a tela deitada para
/// trás. Como a câmera fica na tela, isso diz para onde a câmera aponta —
/// supondo o Mac apoiado numa superfície plana.
///
/// O sensor é um dispositivo HID da Apple (página de uso 0x20 "Sensor", uso
/// 0x8A). Não é uma API documentada: se o Mac não tiver o sensor ou a leitura
/// falhar, `init` ou `read` devolvem `nil` e o app segue sem essa informação.
final class LidAngleSensor {
    private static let usagePage = 0x20
    private static let usage = 0x8A
    private static let appleVendorID = 0x05AC
    private static let reportID: CFIndex = 1
    /// Leituras fora desta faixa são tratadas como erro.
    private static let validRange = 1.0...200.0

    private let manager: IOHIDManager
    private let device: IOHIDDevice

    init?() {
        let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        let matching: [String: Any] = [
            kIOHIDDeviceUsagePageKey: Self.usagePage,
            kIOHIDDeviceUsageKey: Self.usage,
        ]
        IOHIDManagerSetDeviceMatching(manager, matching as CFDictionary)
        guard IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone)) == kIOReturnSuccess else {
            return nil
        }

        let devices = (IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice>) ?? []
        let match = devices.first { candidate in
            (IOHIDDeviceGetProperty(candidate, kIOHIDVendorIDKey as CFString) as? Int) == Self.appleVendorID
        }
        guard let match,
              IOHIDDeviceOpen(match, IOOptionBits(kIOHIDOptionsTypeNone)) == kIOReturnSuccess else {
            IOHIDManagerClose(manager, IOOptionBits(kIOHIDOptionsTypeNone))
            return nil
        }
        self.manager = manager
        self.device = match

        // Só vale se a primeira leitura fizer sentido. Neste ponto o objeto já
        // está completo, então o `deinit` fecha o dispositivo.
        guard read() != nil else { return nil }
    }

    deinit {
        IOHIDDeviceClose(device, IOOptionBits(kIOHIDOptionsTypeNone))
        IOHIDManagerClose(manager, IOOptionBits(kIOHIDOptionsTypeNone))
    }

    /// Abertura atual da tela, em graus.
    func read() -> Double? {
        var report = [UInt8](repeating: 0, count: 8)
        var length = report.count
        let result = IOHIDDeviceGetReport(device, kIOHIDReportTypeFeature, Self.reportID, &report, &length)
        // Formato: [id do relatório, ângulo (byte baixo), ângulo (byte alto)].
        guard result == kIOReturnSuccess, length >= 3 else { return nil }
        let degrees = Double(Int(report[1]) | (Int(report[2]) << 8))
        return Self.validRange.contains(degrees) ? degrees : nil
    }
}
