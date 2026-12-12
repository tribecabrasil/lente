import AVFoundation
import SwiftUI

/// Contagem regressiva antes de gravar. Cobre só a parte de baixo: as
/// primeiras linhas do roteiro continuam visíveis para a pessoa se preparar.
struct CountdownOverlay: View {
    let count: Int

    var body: some View {
        ZStack(alignment: .bottom) {
            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0),
                    .init(color: .clear, location: 0.36),
                    .init(color: .black.opacity(0.95), location: 0.52),
                    .init(color: .black, location: 1),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            VStack(spacing: 0) {
                Text("\(count)")
                    .font(.system(size: 120, weight: .bold, design: .rounded))
                    .foregroundStyle(Color.white)
                    .contentTransition(.numericText(countsDown: true))
                Text("Olhe para a lente")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Theme.textSecondary)
            }
            .padding(.bottom, 26)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.easeOut(duration: 0.25), value: count)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Gravação começa em \(count)")
    }
}

/// Aviso de vídeo salvo, com atalho para o Finder.
struct SavedBanner: View {
    let url: URL
    let onDismiss: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(Theme.good)
            VStack(alignment: .leading, spacing: 1) {
                Text("Vídeo salvo")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.white)
                Text(url.lastPathComponent)
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 8)
            Button("Mostrar no Finder") { RecordingFiles.revealInFinder(url) }
                .buttonStyle(CapsuleButtonStyle(prominent: true))
            DismissButton(action: onDismiss)
        }
        .floatingCard()
    }
}

/// Aviso de problema (câmera, microfone, arquivo).
struct ProblemBanner: View {
    let message: String
    var onDismiss: (() -> Void)?

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(Theme.warn)
            Text(message)
                .font(.system(size: 12.5))
                .foregroundStyle(Color.white.opacity(0.94))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            if let onDismiss { DismissButton(action: onDismiss) }
        }
        .floatingCard()
    }
}

private struct DismissButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) { Image(systemName: "xmark") }
            .buttonStyle(IconButtonStyle(size: 22))
            .accessibilityLabel("Fechar aviso")
    }
}

/// Tela mostrada quando o acesso à câmera foi negado.
struct CameraAccessView: View {
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "video.slash")
                .font(.system(size: 34, weight: .light))
                .foregroundStyle(Theme.textSecondary)
            Text("O Lente precisa da câmera")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(Color.white)
            Text("Libere o acesso em Ajustes do Sistema › Privacidade e Segurança › Câmera e abra o app de novo.")
                .font(.system(size: 13))
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 340)
            Button("Abrir Ajustes do Sistema") {
                CaptureAccess.openPrivacySettings(for: .video)
            }
            .buttonStyle(CapsuleButtonStyle(prominent: true))
            .padding(.top, 4)
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
