import AVFoundation
import Observation
import SwiftUI

/// Estado central do app: junta captura, enquadramento, gravação e teleprompter.
/// O fluxo de gravação fica em `AppState+Recording.swift`.
@MainActor
@Observable
final class AppState {
    enum Phase: Equatable {
        case checkingAccess
        case needsCameraAccess
        case idle
        case countdown(Int)
        case recording(since: Date)
        case saving
    }

    static let shared = AppState()

    var phase: Phase = .checkingAccess
    var cameras: [CaptureDeviceInfo] = []
    var microphones: [CaptureDeviceInfo] = []
    var selectedCameraID: String?
    var selectedMicrophoneID: String?
    var framing: FramingReading = .searching
    /// Mensagem quando a câmera não pôde ser iniciada.
    var cameraProblem: String?
    var microphoneAllowed = true
    /// Tela "Preparar": a imagem da câmera com as orientações de enquadramento.
    var isCoaching = false
    var coach: CoachReport = .waiting
    var lastSavedURL: URL?
    var errorMessage: String?
    var isEditingScript = false {
        didSet {
            if !isEditingScript { syncPrompterWithScript() }
        }
    }

    let script = ScriptStore()
    let scroller = PrompterScroller()
    let engine = CaptureEngine()
    let recorder: VerticalRecorder
    let framingMonitor = FaceFramingMonitor()
    /// Imagem da câmera numa página para o iPhone. Começa desligado.
    let monitor = MonitorController()

    @ObservationIgnored var countdownTask: Task<Void, Never>?
    @ObservationIgnored private var deviceObserver: DeviceChangeObserver?
    @ObservationIgnored private let keyMonitor = KeyMonitor()
    /// Ângulo da tela do Mac; `nil` em Macs sem esse sensor.
    @ObservationIgnored private let lidSensor = LidAngleSensor()

    private init() {
        recorder = VerticalRecorder(queue: engine.sampleQueue)
        Self.connect(engine: engine, recorder: recorder, monitor: framingMonitor, encoder: monitor.encoder)
        monitor.statusProvider = { [weak self] in self?.monitorStatus ?? MonitorStatus() }
        engine.onStateChange = { [weak self] state in self?.engineDidChange(state) }
        framingMonitor.onReading = { [weak self] reading in self?.framing = reading }
        framingMonitor.onCoachReport = { [weak self] report in self?.coach = report }
        keyMonitor.onSpace = { [weak self] in self?.handleSpaceKey() ?? false }
        keyMonitor.start()
        syncPrompterWithScript()
    }

    /// Liga as amostras da câmera ao gravador e ao detector de rosto.
    /// Estas closures rodam na fila de amostras, fora da thread principal.
    private nonisolated static func connect(
        engine: CaptureEngine, recorder: VerticalRecorder, monitor: FaceFramingMonitor,
        encoder: MonitorFrameEncoder
    ) {
        engine.onVideoSample = { sample in
            recorder.appendVideo(sample)
            monitor.consider(sample)
            encoder.consider(sample)
        }
        engine.onAudioSample = { sample in
            recorder.appendAudio(sample)
        }
    }

    // MARK: - Inicialização

    func bootstrap() async {
        guard phase == .checkingAccess else { return }
        guard await CaptureAccess.request(.video) else {
            phase = .needsCameraAccess
            return
        }
        microphoneAllowed = await CaptureAccess.request(.audio)

        selectedCameraID = Preferences.cameraID
        selectedMicrophoneID = Preferences.microphoneID
        refreshDevices()
        deviceObserver = DeviceChangeObserver { [weak self] in
            MainActor.assumeIsolated { self?.devicesChanged() }
        }
        phase = .idle
        applyDevices()
        // Toda sessão começa pela preparação: enquadrar antes de gravar.
        isCoaching = true
    }

    // MARK: - Dispositivos

    var selectedCamera: CaptureDeviceInfo? {
        cameras.first { $0.id == selectedCameraID }
    }

    var hasIPhoneCamera: Bool {
        cameras.contains { $0.kind == .iPhoneCamera }
    }

    /// Verdadeiro quando há imagem chegando da câmera.
    var isCameraLive: Bool {
        switch phase {
        case .checkingAccess, .needsCameraAccess: false
        default: cameraProblem == nil
        }
    }

    var canChangeDevices: Bool { phase == .idle }

    func selectCamera(_ id: String?) {
        guard canChangeDevices, let id, id != selectedCameraID else { return }
        selectedCameraID = id
        Preferences.cameraID = id
        applyDevices()
    }

    func selectMicrophone(_ id: String?) {
        guard canChangeDevices, let id, id != selectedMicrophoneID else { return }
        selectedMicrophoneID = id
        Preferences.microphoneID = id
        applyDevices()
    }

    private func applyDevices() {
        framing = .searching
        coach = .waiting
        // O ângulo da tela só diz algo quando a câmera é a do próprio Mac.
        let usesScreenCamera = selectedCamera?.kind == .builtInCamera
        framingMonitor.reset(screenAngleSensor: usesScreenCamera ? lidSensor : nil)
        cameraProblem = nil
        engine.apply(
            cameraID: selectedCameraID,
            microphoneID: selectedMicrophoneID,
            useMicrophone: microphoneAllowed
        )
    }

    /// Atualiza as listas e garante que a seleção aponta para algo que existe.
    private func refreshDevices() {
        cameras = CameraCatalog.cameras()
        microphones = microphoneAllowed ? CameraCatalog.microphones() : []
        if !cameras.contains(where: { $0.id == selectedCameraID }) {
            selectedCameraID = cameras.first?.id
        }
        if !microphones.contains(where: { $0.id == selectedMicrophoneID }) {
            selectedMicrophoneID = CameraCatalog.defaultMicrophone()?.uniqueID ?? microphones.first?.id
        }
    }

    /// Um dispositivo entrou ou saiu (por exemplo, o iPhone ficou fora de alcance).
    private func devicesChanged() {
        guard phase != .checkingAccess, phase != .needsCameraAccess else { return }
        let previousCamera = selectedCameraID
        let previousMicrophone = selectedMicrophoneID
        refreshDevices()
        guard previousCamera != selectedCameraID || previousMicrophone != selectedMicrophoneID else { return }

        if isRecording {
            stopRecording()
            errorMessage = "A câmera ou o microfone foi desconectado. A gravação foi encerrada e salva."
        } else {
            cancelCountdown()
        }
        applyDevices()
    }

    private func engineDidChange(_ state: CaptureEngine.State) {
        switch state {
        case .running:
            cameraProblem = nil
        case .failed(let message):
            cameraProblem = message
            framing = .searching
            if isRecording { stopRecording() }
            cancelCountdown()
        case .stopped:
            framing = .searching
        }
    }

    // MARK: - Roteiro e teleprompter

    func toggleEditing() {
        guard phase == .idle else { return }
        scroller.pause()
        isCoaching = false
        isEditingScript.toggle()
    }

    func importScript() {
        guard phase == .idle else { return }
        if let problem = script.chooseFile() {
            errorMessage = problem
        } else {
            scroller.pause()
            scroller.rewind()
            syncPrompterWithScript()
        }
    }

    func togglePrompter() {
        guard !isEditingScript, !isCoaching, !script.isEmpty else { return }
        scroller.toggle()
    }

    func rewindPrompter() {
        scroller.rewind()
    }

    func syncPrompterWithScript() {
        scroller.wordCount = script.wordCount
    }

    private func handleSpaceKey() -> Bool {
        switch phase {
        case .idle, .recording:
            guard !isEditingScript, !isCoaching else { return false }
            togglePrompter()
            return true
        default:
            return false
        }
    }

    // MARK: - Preparar o enquadramento

    var canCoach: Bool { phase == .idle }

    /// Abre ou fecha a tela "Preparar".
    func toggleCoach() {
        if isCoaching {
            finishCoach()
        } else {
            openCoach()
        }
    }

    func openCoach() {
        guard canCoach else { return }
        scroller.pause()
        isEditingScript = false
        isCoaching = true
    }

    /// Fecha a preparação e volta ao roteiro.
    func finishCoach() {
        isCoaching = false
    }

    // MARK: - Monitor no iPhone

    /// O que a página do iPhone mostra além da imagem.
    var monitorStatus: MonitorStatus {
        var status = MonitorStatus()
        guard isCameraLive else { return status }
        switch framing.status {
        case .good: status.framing = "good"
        case .adjust: status.framing = "adjust"
        case .searching: status.framing = "searching"
        }
        status.text = framing.status.text
        status.recording = isRecording
        status.coaching = isCoaching
        status.placed = coach.state(of: .distance).isOK && coach.state(of: .position).isOK
        status.ready = coach.isReady
        status.advice = isCoaching ? coach.headline : ""
        return status
    }
}
