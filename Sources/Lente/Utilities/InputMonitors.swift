import AppKit
import SwiftUI

/// Captura a barra de espaço na janela, sem atrapalhar a digitação no editor.
final class KeyMonitor {
    /// Retorna `true` quando a tecla foi usada (e não deve seguir adiante).
    var onSpace: (() -> Bool)?

    private var monitor: Any?
    private static let spaceKeyCode: UInt16 = 49

    func start() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.isPlainSpace(event), !self.isTyping else { return event }
            return self.onSpace?() == true ? nil : event
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }

    deinit { stop() }

    private func isPlainSpace(_ event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
        return event.keyCode == Self.spaceKeyCode && modifiers.isEmpty
    }

    /// Verdadeiro quando o foco está em um campo de texto.
    private var isTyping: Bool {
        NSApp.keyWindow?.firstResponder is NSTextView
    }
}

/// Recebe a rolagem do trackpad ou do mouse sobre a área onde é colocada.
struct ScrollWheelCatcher: NSViewRepresentable {
    /// Deslocamento vertical em pontos; positivo quando o conteúdo deve descer.
    let onScroll: (CGFloat) -> Void

    func makeNSView(context: Context) -> CatcherView {
        let view = CatcherView()
        view.onScroll = onScroll
        return view
    }

    func updateNSView(_ nsView: CatcherView, context: Context) {
        nsView.onScroll = onScroll
    }

    final class CatcherView: NSView {
        var onScroll: ((CGFloat) -> Void)?
        /// Rodas de mouse informam "linhas"; convertemos para pontos.
        private let pointsPerLine: CGFloat = 14

        override func scrollWheel(with event: NSEvent) {
            let delta = event.hasPreciseScrollingDeltas
                ? event.scrollingDeltaY
                : event.scrollingDeltaY * pointsPerLine
            guard delta != 0 else { return }
            onScroll?(delta)
        }
    }
}
