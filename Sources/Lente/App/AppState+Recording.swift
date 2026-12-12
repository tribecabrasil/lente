import Foundation

/// Fluxo de gravação: contagem regressiva, início, parada e salvamento.
extension AppState {
    static let countdownSeconds = 3

    var isRecording: Bool {
        if case .recording = phase { return true }
        return false
    }

    var isCountingDown: Bool {
        if case .countdown = phase { return true }
        return false
    }

    /// O botão de gravar faz algo nesta fase?
    var canToggleRecording: Bool {
        switch phase {
        case .idle: cameraProblem == nil
        case .countdown, .recording: true
        default: false
        }
    }

    /// Botão vermelho: inicia a contagem, cancela a contagem ou encerra a gravação.
    func toggleRecording() {
        switch phase {
        case .idle: beginCountdown()
        case .countdown: cancelCountdown()
        case .recording: stopRecording()
        default: break
        }
    }

    // MARK: - Contagem regressiva

    func beginCountdown() {
        guard phase == .idle else { return }
        guard cameraProblem == nil else {
            errorMessage = cameraProblem
            return
        }
        isEditingScript = false
        isCoaching = false
        lastSavedURL = nil
        errorMessage = nil
        scroller.pause()
        scroller.rewind()

        countdownTask = Task { [weak self] in
            for remaining in stride(from: Self.countdownSeconds, through: 1, by: -1) {
                guard !Task.isCancelled else { return }
                self?.phase = .countdown(remaining)
                try? await Task.sleep(for: .seconds(1))
            }
            guard !Task.isCancelled else { return }
            self?.startRecording()
        }
    }

    func cancelCountdown() {
        countdownTask?.cancel()
        countdownTask = nil
        if isCountingDown { phase = .idle }
    }

    // MARK: - Gravação

    private func startRecording() {
        countdownTask = nil
        let url: URL
        do {
            url = try RecordingFiles.nextURL()
        } catch {
            phase = .idle
            errorMessage = "Não foi possível criar a pasta de vídeos: \(error.localizedDescription)"
            return
        }

        recorder.start(url: url, audioSettings: engine.writerAudioSettings) { [weak self] result in
            guard let self else { return }
            switch result {
            case .success:
                phase = .recording(since: Date())
                if !script.isEmpty { scroller.start() }
            case .failure(let error):
                phase = .idle
                errorMessage = error.localizedDescription
            }
        }
    }

    /// Encerra e salva. `completion` é chamado quando o arquivo está fechado
    /// (ou de imediato, se não havia gravação).
    func stopRecording(completion: (() -> Void)? = nil) {
        guard isRecording else {
            completion?()
            return
        }
        phase = .saving
        scroller.pause()

        recorder.stop { [weak self] result in
            defer { completion?() }
            guard let self else { return }
            switch result {
            case .success(let url):
                lastSavedURL = url
            case .failure(let error):
                errorMessage = "A gravação não foi salva: \(error.localizedDescription)"
            }
            phase = .idle
        }
    }

    /// Chamado ao sair do app: fecha o arquivo antes de encerrar, senão o vídeo fica ilegível.
    func finishBeforeQuitting(completion: @escaping () -> Void) {
        cancelCountdown()
        guard isRecording else {
            completion()
            return
        }
        stopRecording(completion: completion)
    }
}
