import CoreImage
import CoreImage.CIFilterBuiltins
import SwiftUI

/// Painel "Ver no iPhone": liga o monitor e mostra o QR code do link.
struct MonitorPanel: View {
    @Environment(AppState.self) private var app

    var body: some View {
        let monitor = app.monitor
        VStack(alignment: .leading, spacing: 12) {
            Text("Ver no iPhone")
                .font(.system(size: 16, weight: .bold))

            switch monitor.state {
            case .off:
                Text("Mostra a imagem da câmera no Safari do iPhone, sem instalar nada. Os dois aparelhos precisam estar no mesmo Wi-Fi.")
                    .fixedSize(horizontal: false, vertical: true)
                Button("Ligar") { monitor.start() }
                    .buttonStyle(CapsuleButtonStyle(prominent: true))
            case .starting:
                ProgressView().controlSize(.small)
            case .on(let url):
                connected(url: url, viewers: monitor.viewers)
            case .failed(let message):
                Label(message, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(Theme.warn)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Tentar de novo") { monitor.start() }
                    .buttonStyle(CapsuleButtonStyle(prominent: true))
            }

            Divider()
            Text("Enquanto estiver ligado, quem estiver na mesma rede e tiver este link vê a sua câmera. Desligue ao terminar.")
                .font(.system(size: 11))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.system(size: 12.5))
        .foregroundStyle(Color.white.opacity(0.92))
        .padding(16)
        .frame(width: 288)
    }

    @ViewBuilder
    private func connected(url: String, viewers: Int) -> some View {
        HStack {
            Spacer(minLength: 0)
            QRCodeView(text: url)
                .frame(width: 190, height: 190)
            Spacer(minLength: 0)
        }
        Text("Aponte a câmera do iPhone para o código e toque no link. Mesmo Wi-Fi nos dois.")
            .fixedSize(horizontal: false, vertical: true)
        Text(url)
            .font(.system(size: 11.5, design: .monospaced))
            .foregroundStyle(Theme.textSecondary)
            .textSelection(.enabled)
            .lineLimit(2)
        Label(viewersText(viewers), systemImage: viewers > 0 ? "checkmark.circle.fill" : "circle.dotted")
            .foregroundStyle(viewers > 0 ? Theme.good : Theme.textSecondary)
        Text("Se o iPhone não conectar, aceite o aviso do macOS sobre conexões de entrada. Para a tela do iPhone não apagar, ponha o Bloqueio Automático em Nunca.")
            .font(.system(size: 11))
            .foregroundStyle(Theme.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
        HStack(spacing: 8) {
            Button("Desligar") { app.monitor.stop() }
                .buttonStyle(CapsuleButtonStyle(prominent: true))
            Button("Novo link") { app.monitor.regenerateLink() }
                .buttonStyle(CapsuleButtonStyle())
                .help("Troca o código: o link antigo deixa de funcionar")
        }
    }

    private func viewersText(_ viewers: Int) -> String {
        switch viewers {
        case 0: "Nenhum aparelho conectado ainda"
        case 1: "1 aparelho vendo a imagem"
        default: "\(viewers) aparelhos vendo a imagem"
        }
    }
}

/// QR code de um texto, em preto sobre branco.
struct QRCodeView: View {
    let text: String

    var body: some View {
        if let image = Self.image(for: text) {
            Image(decorative: image, scale: 1)
                .interpolation(.none)
                .resizable()
                .aspectRatio(1, contentMode: .fit)
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white))
                .accessibilityLabel("QR code do link do monitor")
        } else {
            Image(systemName: "qrcode")
                .font(.system(size: 60))
                .foregroundStyle(Theme.textSecondary)
        }
    }

    /// Gera o QR code já ampliado, com bordas nítidas (sem suavização), para
    /// a câmera do iPhone ler com facilidade.
    static func image(for text: String) -> CGImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        let crisp = output
            .samplingNearest()
            .transformed(by: CGAffineTransform(scaleX: 12, y: 12))
        return CIContext().createCGImage(crisp, from: crisp.extent)
    }
}
