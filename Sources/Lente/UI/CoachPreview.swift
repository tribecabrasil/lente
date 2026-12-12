import AVFoundation
import SwiftUI

/// A imagem da câmera durante a preparação, com as guias por cima.
/// É o único lugar do app em que a pessoa se vê — e só antes de gravar.
struct CoachPreview: View {
    let session: AVCaptureSession
    let report: CoachReport
    var rules: CoachRules = .standard

    private var corner: RoundedRectangle {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
    }

    /// As guias ficam verdes quando distância e posição estão aprovadas.
    private var isPlaced: Bool {
        report.state(of: .distance).isOK && report.state(of: .position).isOK
    }

    private var guideColor: Color {
        isPlaced ? Theme.good : Color.white.opacity(0.85)
    }

    var body: some View {
        CameraPreview(session: session)
            .overlay { guides }
            .aspectRatio(VerticalCrop.aspect, contentMode: .fit)
            .clipShape(corner)
            .overlay(corner.strokeBorder(borderColor, lineWidth: 2))
            .animation(.easeOut(duration: 0.2), value: isPlaced)
            .animation(.easeOut(duration: 0.2), value: report.isReady)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Imagem da câmera com as guias de enquadramento")
    }

    private var borderColor: Color {
        report.isReady ? Theme.good : Color.white.opacity(0.22)
    }

    /// Oval onde o rosto deve ficar e a linha onde os olhos devem estar.
    private var guides: some View {
        Canvas { context, size in
            let frame = CGRect(origin: .zero, size: size)
            let dash = StrokeStyle(lineWidth: 2, lineCap: .round, dash: [7, 7])

            // O retângulo da Vision é mais largo que o rosto; a oval é um pouco mais estreita.
            let face = VerticalCrop.denormalize(rules.idealFace, in: frame)
            let oval = face.insetBy(dx: face.width * 0.14, dy: -face.height * 0.06)
            context.stroke(Path(ellipseIn: oval), with: .color(guideColor), style: dash)

            let eyeY = rules.idealEyeLine * size.height
            var eyeLine = Path()
            eyeLine.move(to: CGPoint(x: 10, y: eyeY))
            eyeLine.addLine(to: CGPoint(x: oval.minX - 8, y: eyeY))
            eyeLine.move(to: CGPoint(x: oval.maxX + 8, y: eyeY))
            eyeLine.addLine(to: CGPoint(x: size.width - 10, y: eyeY))
            context.stroke(eyeLine, with: .color(guideColor.opacity(0.7)), lineWidth: 1.5)

            context.draw(
                Text("olhos")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundColor(guideColor),
                at: CGPoint(x: 12, y: eyeY - 9),
                anchor: .leading
            )
        }
        .allowsHitTesting(false)
    }
}

/// Imagem ao vivo da sessão de captura, preenchendo o quadro 9:16 — o mesmo
/// recorte central que vai para o vídeo. Espelhada, como um espelho: mover-se
/// para a esquerda move a imagem para a esquerda. O vídeo gravado não é espelhado.
struct CameraPreview: NSViewRepresentable {
    let session: AVCaptureSession

    func makeNSView(context: Context) -> PreviewView { PreviewView(session: session) }
    func updateNSView(_ nsView: PreviewView, context: Context) {}

    static func dismantleNSView(_ nsView: PreviewView, coordinator: ()) {
        nsView.detach()
    }

    final class PreviewView: NSView {
        private let previewLayer: AVCaptureVideoPreviewLayer

        init(session: AVCaptureSession) {
            previewLayer = AVCaptureVideoPreviewLayer(session: session)
            previewLayer.videoGravity = .resizeAspectFill
            super.init(frame: .zero)

            let container = CALayer()
            container.backgroundColor = NSColor.black.cgColor
            container.masksToBounds = true
            // Espelha o conteúdo em torno do centro, sem mexer na geometria da camada de vídeo.
            container.sublayerTransform = CATransform3DMakeScale(-1, 1, 1)
            previewLayer.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
            container.addSublayer(previewLayer)
            layer = container
            wantsLayer = true
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) não é usado")
        }

        override func layout() {
            super.layout()
            // Sem animação implícita, para a imagem acompanhar o redimensionamento.
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            previewLayer.frame = bounds
            CATransaction.commit()
        }

        func detach() {
            previewLayer.session = nil
        }
    }
}
