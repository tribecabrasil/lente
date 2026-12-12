import AppKit
import SwiftUI
import WebKit
import XCTest
@testable import Lente

/// Gera capturas das telas principais, sem precisar de câmera nem de permissão
/// de gravação de tela. Só roda quando a pasta de saída é informada:
///
///     LENTE_SNAPSHOT_DIR=/tmp/lente-telas swift test --filter SnapshotTests
@MainActor
final class SnapshotTests: XCTestCase {
    private var size = CGSize(width: 620, height: 820)
    private let script = """
    Um cliente meu captou mil leads
    nos últimos vinte e oito dias.

    De setenta a oitenta por cento, orgânico.
    Vindo do Google e do ChatGPT.


    E não foi pedindo um texto pra IA
    e publicando.

    Isso todo mundo faz.
    E é por isso que não funciona.


    O Google e o ChatGPT têm um objetivo só:
    entregar a melhor resposta
    pro usuário DELES.
    """

    func testRenderMainScreens() throws {
        guard let folder = ProcessInfo.processInfo.environment["LENTE_SNAPSHOT_DIR"] else {
            throw XCTSkip("Defina LENTE_SNAPSHOT_DIR para gerar as capturas.")
        }
        let directory = URL(fileURLWithPath: folder, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        let app = AppState.shared
        app.script.text = script
        app.syncPrompterWithScript()
        app.scroller.setSpeed(Preferences.defaultWordsPerMinute)
        app.scroller.setFontSize(Preferences.defaultFontSize)
        app.cameras = [
            CaptureDeviceInfo(id: "mac", name: "Câmera do MacBook", kind: .builtInCamera),
            CaptureDeviceInfo(id: "iphone", name: "Câmera do iPhone", kind: .iPhoneCamera),
        ]
        app.selectedCameraID = "mac"
        let centered = FramingRules.standard.targetZone

        app.phase = .idle
        app.framing = FramingReading(status: .good, face: centered)
        try save("1-pronto-enquadrado", app: app, to: directory)

        app.framing = FramingReading(
            status: .adjust(.moveLeft),
            face: centered.offsetBy(dx: -0.3, dy: 0.05)
        )
        try save("2-pronto-fora-do-quadro", app: app, to: directory)

        app.framing = .searching
        app.phase = .countdown(3)
        try save("3-contagem", app: app, to: directory)

        app.framing = FramingReading(status: .good, face: centered)
        app.phase = .recording(since: Date().addingTimeInterval(-47))
        try save("4-gravando", app: app, to: directory)

        app.phase = .idle
        app.lastSavedURL = URL(fileURLWithPath: "/Users/exemplo/Movies/Lente/Lente 2026-12-10 13.07.45.mp4")
        try save("5-salvo", app: app, to: directory)

        app.lastSavedURL = nil
        app.isEditingScript = true
        try save("6-editor", app: app, to: directory)

        app.isEditingScript = false
        try renderCoachScreens(app: app, to: directory)

        app.phase = .needsCameraAccess
        try save("7-sem-acesso", app: app, to: directory)
    }

    /// A página do iPhone aberta no WebKit (o motor do Safari), recebendo
    /// quadros de teste de um servidor de verdade: três faixas coloridas, com o
    /// vermelho à esquerda na origem — na página, espelhada, ele aparece à direita.
    func testRenderMonitorPageInWebKit() async throws {
        guard let folder = ProcessInfo.processInfo.environment["LENTE_SNAPSHOT_DIR"] else {
            throw XCTSkip("Defina LENTE_SNAPSHOT_DIR para gerar as capturas.")
        }
        let directory = URL(fileURLWithPath: folder, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        var status = MonitorStatus()
        status.framing = "adjust"
        status.text = "Rosto baixo: suba um pouco"
        status.coaching = true
        status.advice = "O seu rosto está baixo no quadro e sobra espaço em cima. Sente-se mais alto."
        let statusData = try JSONEncoder().encode(status)
        let page = MonitorPage.html()
        let server = MonitorServer(token: "captura", content: .init(page: { page }, status: { statusData }))
        let port: UInt16 = try await withCheckedThrowingContinuation { continuation in
            server.start(preferredPort: 0) { continuation.resume(with: $0) }
        }
        defer { server.stop() }

        let frame = try SyntheticMedia.bandedFrame(width: 1080, height: 1920)
        let jpeg = try XCTUnwrap(MonitorFrameEncoder().encode(frame))
        let camera = Task {
            while !Task.isCancelled {
                server.publish(frame: jpeg)
                try? await Task.sleep(for: .milliseconds(80))
            }
        }
        defer { camera.cancel() }

        // Tamanho de tela de um iPhone, em pontos.
        let webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        let window = NSWindow(contentRect: webView.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = webView
        webView.load(URLRequest(url: try XCTUnwrap(URL(string: "http://127.0.0.1:\(port)/captura"))))
        try await Task.sleep(for: .seconds(4))

        let image = try await webView.takeSnapshot(configuration: nil)
        let tiff = try XCTUnwrap(image.tiffRepresentation)
        let png = try XCTUnwrap(NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]))
        try png.write(to: directory.appendingPathComponent("12-pagina-do-iphone.png"))
    }

    /// O painel "Ver no iPhone" com o monitor ligado de verdade (QR code e link).
    func testRenderMonitorPanel() async throws {
        guard let folder = ProcessInfo.processInfo.environment["LENTE_SNAPSHOT_DIR"] else {
            throw XCTSkip("Defina LENTE_SNAPSHOT_DIR para gerar as capturas.")
        }
        let directory = URL(fileURLWithPath: folder, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        let app = AppState.shared
        app.monitor.start()
        defer { app.monitor.stop() }
        for _ in 0..<30 where app.monitor.state == .starting {
            try await Task.sleep(for: .milliseconds(100))
        }
        guard case .on = app.monitor.state else {
            throw XCTSkip("Sem rede local para ligar o monitor: \(app.monitor.state)")
        }

        let panel = MonitorPanel()
            .environment(app)
            .preferredColorScheme(.dark)
            .background(Color(white: 0.12))
        let host = NSHostingView(rootView: panel)
        host.frame = CGRect(origin: .zero, size: host.fittingSize)
        let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(300))

        let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        let png = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
        try png.write(to: directory.appendingPathComponent("13-painel-ver-no-iphone.png"))
        window.contentView = nil
    }

    /// A tela "Preparar" em três momentos (a imagem da câmera fica preta no teste).
    private func renderCoachScreens(app: AppState, to directory: URL) throws {
        let coach = SetupCoach()
        let light = LightReading(face: 0.56, background: 0.62, sideDifference: 0.06)
        app.isCoaching = true

        app.framing = .searching
        app.coach = CoachReport(
            checks: coach.checks(for: nil, screenAngle: 132), hasFace: false, screenAngle: 132
        )
        try save("8-preparar-tela-deitada", app: app, to: directory)

        let lowFace = FaceSample(
            rect: CGRect(x: 0.19, y: 0.419, width: 0.533, height: 0.30),
            roll: -1, yaw: 5, pitch: -1, light: light
        )
        app.framing = FramingReading(status: .adjust(.moveUp), face: lowFace.rect)
        app.coach = CoachReport(
            checks: coach.checks(for: lowFace, screenAngle: 98), hasFace: true, screenAngle: 98
        )
        try save("9-preparar-rosto-baixo", app: app, to: directory)

        let ideal = FaceSample(rect: CoachRules.standard.idealFace, roll: 0, yaw: 0, pitch: 0, light: light)
        app.framing = FramingReading(status: .good, face: ideal.rect)
        app.coach = CoachReport(
            checks: coach.checks(for: ideal, screenAngle: 95), hasFace: true, screenAngle: 95
        )
        try save("10-preparar-pronto", app: app, to: directory)

        // A mesma tela numa janela pequena, para conferir que nada é cortado.
        size = CGSize(width: 560, height: 600)
        app.coach = CoachReport(
            checks: coach.checks(for: nil, screenAngle: 132), hasFace: false, screenAngle: 132
        )
        try save("11-preparar-janela-pequena", app: app, to: directory)
        size = CGSize(width: 620, height: 820)

        app.isCoaching = false
        app.coach = .waiting
    }

    private func save(_ name: String, app: AppState, to directory: URL) throws {
        let root = MainView()
            .environment(app)
            .preferredColorScheme(.dark)
        let host = NSHostingView(rootView: root)
        host.frame = CGRect(origin: .zero, size: size)

        let window = NSWindow(
            contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false
        )
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        // Dá tempo ao SwiftUI de medir o texto e assentar o layout.
        RunLoop.main.run(until: Date().addingTimeInterval(0.4))

        let bounds = host.bounds
        let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: bounds))
        host.cacheDisplay(in: bounds, to: bitmap)
        let png = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
        try png.write(to: directory.appendingPathComponent("\(name).png"))
        window.contentView = nil
    }
}
