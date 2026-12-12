import SwiftUI

/// Janela principal: sinal de enquadramento no topo, teleprompter no meio e
/// controles embaixo. A imagem da câmera só aparece na tela "Preparar".
struct MainView: View {
    @Environment(AppState.self) private var app

    var body: some View {
        VStack(spacing: 0) {
            StatusStrip(status: app.framing.status, isActive: app.isCameraLive)
            TopBarView()
            stage
            ControlBarView()
        }
        .background(Theme.background)
        .ignoresSafeArea()
        .frame(minWidth: 560, minHeight: 600)
        .background(WindowConfigurator())
        .task { await app.bootstrap() }
    }

    /// Área central, com os avisos e a contagem por cima.
    private var stage: some View {
        ZStack {
            content
            if case .countdown(let count) = app.phase {
                CountdownOverlay(count: count)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .bottom) { banners }
        .animation(.easeOut(duration: 0.2), value: app.isCoaching)
        .animation(.easeOut(duration: 0.2), value: app.phase)
    }

    @ViewBuilder
    private var content: some View {
        switch app.phase {
        case .checkingAccess:
            ProgressView()
                .controlSize(.small)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .needsCameraAccess:
            CameraAccessView()
        default:
            if app.isCoaching {
                CoachView()
            } else if app.isEditingScript {
                ScriptEditorView()
            } else {
                PrompterView()
            }
        }
    }

    /// Avisos empilhados logo acima da barra de controles.
    private var banners: some View {
        VStack(spacing: 8) {
            if let problem = app.cameraProblem {
                ProblemBanner(message: problem)
            }
            if !app.microphoneAllowed, app.isCameraLive, !app.isRecording {
                ProblemBanner(message: "Sem acesso ao microfone: os vídeos serão gravados sem som.")
            }
            if let message = app.errorMessage {
                ProblemBanner(message: message) { app.errorMessage = nil }
            }
            if let url = app.lastSavedURL {
                SavedBanner(url: url) { app.lastSavedURL = nil }
            }
        }
        .frame(maxWidth: 520)
        .padding(.horizontal, 16)
        .padding(.bottom, 12)
        .animation(.easeOut(duration: 0.2), value: app.lastSavedURL)
        .animation(.easeOut(duration: 0.2), value: app.errorMessage)
    }
}
