import SwiftUI

/// Barra do topo: escolha de câmera, sinal de enquadramento e atalhos do roteiro.
struct TopBarView: View {
    @Environment(AppState.self) private var app
    @State private var isMonitorPanelOpen = false

    var body: some View {
        ZStack {
            if app.isCameraLive {
                FramingIndicatorView(reading: app.framing)
            }
            HStack(spacing: 8) {
                DeviceMenu()
                Spacer(minLength: 0)
                monitorButton
                coachButton
                scriptButton
            }
            // Espaço para os botões de fechar/minimizar da janela.
            .padding(.leading, 80)
            .padding(.trailing, 14)
        }
        .frame(height: 58)
    }

    private var monitorButton: some View {
        Button {
            isMonitorPanelOpen.toggle()
        } label: {
            Image(systemName: "iphone")
        }
        .buttonStyle(IconButtonStyle(isActive: app.monitor.isOn))
        .help("Ver a imagem da câmera no iPhone")
        .accessibilityLabel("Ver no iPhone")
        .popover(isPresented: $isMonitorPanelOpen, arrowEdge: .bottom) {
            MonitorPanel()
                .environment(app)
                .preferredColorScheme(.dark)
        }
    }

    private var coachButton: some View {
        Button {
            app.toggleCoach()
        } label: {
            Image(systemName: "person.crop.rectangle")
        }
        .buttonStyle(IconButtonStyle(isActive: app.isCoaching))
        .disabled(!app.canCoach)
        .help("Preparar: ver a imagem e ajustar ângulo, distância, posição e luz antes de gravar")
        .accessibilityLabel("Preparar enquadramento")
    }

    private var scriptButton: some View {
        Button {
            app.toggleEditing()
        } label: {
            Image(systemName: app.isEditingScript ? "checkmark" : "pencil")
        }
        .buttonStyle(IconButtonStyle(isActive: app.isEditingScript))
        .disabled(app.phase != .idle)
        .help(app.isEditingScript ? "Concluir a edição do roteiro" : "Editar o roteiro")
        .accessibilityLabel(app.isEditingScript ? "Concluir edição" : "Editar roteiro")
    }
}

/// Menu de câmera e microfone.
struct DeviceMenu: View {
    @Environment(AppState.self) private var app

    var body: some View {
        Menu {
            Picker("Câmera", selection: cameraSelection) {
                ForEach(app.cameras) { device in
                    Label(device.name, systemImage: device.symbolName)
                        .tag(Optional(device.id))
                }
            }
            .pickerStyle(.inline)

            if !app.hasIPhoneCamera {
                Text("iPhone: deixe por perto, bloqueado, com Wi-Fi e Bluetooth ligados")
            }

            if app.microphoneAllowed {
                Picker("Microfone", selection: microphoneSelection) {
                    ForEach(app.microphones) { device in
                        Label(device.name, systemImage: device.symbolName)
                            .tag(Optional(device.id))
                    }
                }
                .pickerStyle(.inline)
            } else {
                Divider()
                Button("Sem acesso ao microfone. Abrir Ajustes…") {
                    CaptureAccess.openPrivacySettings(for: .audio)
                }
            }
        } label: {
            Image(systemName: app.selectedCamera?.symbolName ?? "video")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.92))
                .frame(width: 22, height: 22)
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(Capsule().fill(Color.white.opacity(0.11)))
        .disabled(!app.canChangeDevices)
        .opacity(app.canChangeDevices ? 1 : 0.4)
        .help(menuHelp)
        .accessibilityLabel("Câmera e microfone")
    }

    private var menuHelp: String {
        guard let camera = app.selectedCamera else { return "Escolher câmera e microfone" }
        return "Câmera: \(camera.name)"
    }

    private var cameraSelection: Binding<String?> {
        Binding(
            get: { app.selectedCameraID },
            set: { app.selectCamera($0) }
        )
    }

    private var microphoneSelection: Binding<String?> {
        Binding(
            get: { app.selectedMicrophoneID },
            set: { app.selectMicrophone($0) }
        )
    }
}
