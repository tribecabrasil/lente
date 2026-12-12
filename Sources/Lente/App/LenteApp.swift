import AppKit
import SwiftUI

@main
struct LenteApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var app = AppState.shared

    var body: some Scene {
        Window("Lente", id: "main") {
            MainView()
                .environment(app)
                .preferredColorScheme(.dark)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentMinSize)
        .defaultSize(width: 620, height: 820)
        .commands { LenteCommands(app: app) }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    /// Se houver gravação em andamento, fecha o arquivo antes de sair.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let app = AppState.shared
        guard app.isRecording || app.isCountingDown else { return .terminateNow }
        app.finishBeforeQuitting {
            NSApp.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }
}

/// Menus e atalhos de teclado.
struct LenteCommands: Commands {
    let app: AppState

    var body: some Commands {
        CommandGroup(replacing: .newItem) {}

        CommandMenu("Gravação") {
            Button("Gravar / Parar") { app.toggleRecording() }
                .keyboardShortcut("r", modifiers: .command)
            Divider()
            Button("Abrir pasta de vídeos") { RecordingFiles.openFolder() }
                .keyboardShortcut("o", modifiers: [.command, .shift])
            Button("Preparar enquadramento") { app.toggleCoach() }
                .keyboardShortcut("p", modifiers: [.command, .shift])
        }

        CommandMenu("Teleprompter") {
            Button("Editar roteiro") { app.toggleEditing() }
                .keyboardShortcut("e", modifiers: .command)
            Button("Abrir roteiro…") { app.importScript() }
                .keyboardShortcut("o", modifiers: .command)
            Divider()
            Button("Rolar / Pausar (espaço)") { app.togglePrompter() }
            Button("Voltar ao início") { app.rewindPrompter() }
                .keyboardShortcut(.return, modifiers: .command)
            Divider()
            Button("Mais rápido") { app.scroller.stepSpeed(by: 10) }
                .keyboardShortcut(.upArrow, modifiers: [.command, .option])
            Button("Mais devagar") { app.scroller.stepSpeed(by: -10) }
                .keyboardShortcut(.downArrow, modifiers: [.command, .option])
            Button("Aumentar texto") { app.scroller.stepFont(by: 2) }
                .keyboardShortcut("=", modifiers: .command)
            Button("Diminuir texto") { app.scroller.stepFont(by: -2) }
                .keyboardShortcut("-", modifiers: .command)
        }
    }
}
