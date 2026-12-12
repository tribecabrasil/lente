import AppKit
import SwiftUI

/// View invisível que dá acesso à NSWindow para ajustar aparência e posição.
struct WindowConfigurator: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { ConfiguratorView() }
    func updateNSView(_ nsView: NSView, context: Context) {}

    private final class ConfiguratorView: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window else { return }
            WindowPlacement.style(window)
            WindowPlacement.placeNearCameraOnFirstLaunch(window)
        }
    }
}

enum WindowPlacement {
    /// Janela escura, sem barra de título visível, arrastável pelo fundo.
    static func style(_ window: NSWindow) {
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.backgroundColor = .black
    }

    /// Origem (canto inferior esquerdo) que encosta a janela no topo, centralizada.
    static func topCenterOrigin(windowSize: CGSize, visibleFrame: CGRect) -> CGPoint {
        let x = visibleFrame.midX - windowSize.width / 2
        let y = visibleFrame.maxY - windowSize.height
        return CGPoint(
            x: max(visibleFrame.minX, x.rounded()),
            y: max(visibleFrame.minY, y.rounded())
        )
    }

    /// Na primeira abertura, encosta a janela no topo da tela que tem a câmera:
    /// quanto mais perto da lente fica o texto, mais o olhar parece direto.
    /// Depois disso vale a posição que a pessoa escolher.
    static func placeNearCameraOnFirstLaunch(_ window: NSWindow) {
        guard !Preferences.windowPlaced else { return }
        Preferences.windowPlaced = true
        DispatchQueue.main.async {
            guard let screen = builtInScreen() ?? window.screen ?? NSScreen.main else { return }
            let origin = topCenterOrigin(windowSize: window.frame.size, visibleFrame: screen.visibleFrame)
            window.setFrameOrigin(origin)
        }
    }

    /// A tela embutida do Mac, que é onde fica a câmera.
    private static func builtInScreen() -> NSScreen? {
        NSScreen.screens.first { screen in
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
                return false
            }
            return CGDisplayIsBuiltin(number.uint32Value) != 0
        }
    }
}
