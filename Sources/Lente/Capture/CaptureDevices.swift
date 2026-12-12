import AppKit
import AVFoundation

/// Descrição leve de uma câmera ou microfone, para a interface.
struct CaptureDeviceInfo: Identifiable, Equatable {
    enum Kind: Equatable {
        case builtInCamera
        case iPhoneCamera
        case externalCamera
        case microphone
    }

    let id: String
    let name: String
    let kind: Kind

    var symbolName: String {
        switch kind {
        case .builtInCamera: "laptopcomputer"
        case .iPhoneCamera: "iphone"
        case .externalCamera: "web.camera"
        case .microphone: "mic"
        }
    }
}

/// Descobre as câmeras e os microfones disponíveis.
enum CameraCatalog {
    /// `.continuityCamera` é o iPhone (exige NSCameraUseContinuityCameraDeviceType no Info.plist).
    /// A câmera "Visão da Mesa" fica de fora de propósito.
    private static let cameraTypes: [AVCaptureDevice.DeviceType] = [
        .builtInWideAngleCamera, .continuityCamera, .external,
    ]

    static func cameraDevices() -> [AVCaptureDevice] {
        let discovery = AVCaptureDevice.DiscoverySession(
            deviceTypes: cameraTypes, mediaType: .video, position: .unspecified
        )
        var seen = Set<String>()
        return discovery.devices
            .filter { seen.insert($0.uniqueID).inserted }
            .sorted { sortKey($0) < sortKey($1) }
    }

    static func microphoneDevices() -> [AVCaptureDevice] {
        let discovery = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.microphone], mediaType: .audio, position: .unspecified
        )
        return discovery.devices
    }

    static func cameras() -> [CaptureDeviceInfo] { cameraDevices().map(info(for:)) }

    static func microphones() -> [CaptureDeviceInfo] {
        microphoneDevices().map { CaptureDeviceInfo(id: $0.uniqueID, name: $0.localizedName, kind: .microphone) }
    }

    static func camera(id: String?) -> AVCaptureDevice? {
        guard let id else { return nil }
        return cameraDevices().first { $0.uniqueID == id }
    }

    static func microphone(id: String?) -> AVCaptureDevice? {
        guard let id else { return nil }
        return microphoneDevices().first { $0.uniqueID == id }
    }

    /// A câmera do Mac quando existe; senão a primeira encontrada.
    static func defaultCamera() -> AVCaptureDevice? { cameraDevices().first }

    static func defaultMicrophone() -> AVCaptureDevice? {
        AVCaptureDevice.default(for: .audio) ?? microphoneDevices().first
    }

    static func info(for device: AVCaptureDevice) -> CaptureDeviceInfo {
        CaptureDeviceInfo(id: device.uniqueID, name: device.localizedName, kind: kind(of: device))
    }

    private static func kind(of device: AVCaptureDevice) -> CaptureDeviceInfo.Kind {
        if device.isContinuityCamera { return .iPhoneCamera }
        if device.deviceType == .builtInWideAngleCamera { return .builtInCamera }
        return .externalCamera
    }

    /// Ordem do menu: câmera do Mac, iPhone, demais; depois por nome.
    private static func sortKey(_ device: AVCaptureDevice) -> (Int, String) {
        let rank: Int
        switch kind(of: device) {
        case .builtInCamera: rank = 0
        case .iPhoneCamera: rank = 1
        default: rank = 2
        }
        return (rank, device.localizedName)
    }
}

/// Avisa quando uma câmera ou microfone é conectado ou removido
/// (por exemplo, quando o iPhone entra ou sai do alcance).
final class DeviceChangeObserver {
    private var tokens: [NSObjectProtocol] = []

    init(onChange: @escaping () -> Void) {
        let names: [Notification.Name] = [
            AVCaptureDevice.wasConnectedNotification,
            AVCaptureDevice.wasDisconnectedNotification,
        ]
        for name in names {
            let token = NotificationCenter.default.addObserver(
                forName: name, object: nil, queue: .main
            ) { _ in onChange() }
            tokens.append(token)
        }
    }

    deinit {
        tokens.forEach(NotificationCenter.default.removeObserver)
    }
}

/// Permissões de câmera e microfone.
enum CaptureAccess {
    static func isGranted(_ type: AVMediaType) -> Bool {
        AVCaptureDevice.authorizationStatus(for: type) == .authorized
    }

    /// Pede a permissão se ainda não foi decidida. Retorna se o acesso está liberado.
    static func request(_ type: AVMediaType) async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: type) {
        case .authorized:
            return true
        case .notDetermined:
            return await AVCaptureDevice.requestAccess(for: type)
        default:
            return false
        }
    }

    /// Abre os Ajustes do Sistema na tela de privacidade correspondente.
    static func openPrivacySettings(for type: AVMediaType) {
        let pane = type == .audio ? "Privacy_Microphone" : "Privacy_Camera"
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") else {
            return
        }
        NSWorkspace.shared.open(url)
    }
}
