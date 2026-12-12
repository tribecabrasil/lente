import Foundation
import Observation

/// O que o iPhone precisa saber além da imagem.
struct MonitorStatus: Codable, Equatable {
    /// "good", "adjust" ou "searching": define a cor do sinal.
    var framing = "searching"
    /// Texto do sinal ("Enquadrado", "Mais para a sua esquerda"...).
    var text = "Aguardando a câmera"
    var recording = false
    /// A tela "Preparar" está aberta no Mac: mostra as guias e a orientação.
    var coaching = false
    /// Distância e posição aprovadas: as guias ficam verdes.
    var placed = false
    var ready = false
    var advice = ""
}

/// Liga e desliga o monitor no iPhone: a imagem da câmera servida numa página
/// da rede local. Começa sempre desligado; só funciona enquanto o app está aberto.
@MainActor
@Observable
final class MonitorController {
    enum State: Equatable {
        case off
        case starting
        case on(url: String)
        case failed(String)
    }

    static let preferredPort: UInt16 = 8787

    private(set) var state: State = .off
    /// Quantos aparelhos estão vendo a imagem agora.
    private(set) var viewers = 0

    let encoder = MonitorFrameEncoder()
    /// Informa o estado atual do app; consultado duas vezes por segundo enquanto ligado.
    @ObservationIgnored var statusProvider: (() -> MonitorStatus)?

    @ObservationIgnored private var server: MonitorServer?
    @ObservationIgnored private var statusTimer: Timer?
    @ObservationIgnored private let status = Locked(MonitorStatus())

    var isOn: Bool {
        if case .off = state { return false }
        return true
    }

    func toggle() {
        if isOn { stop() } else { start() }
    }

    func start() {
        guard !isOn else { return }
        guard let address = NetworkAddress.localIPv4Addresses().first else {
            state = .failed("O Mac não está em nenhuma rede. Conecte-o ao mesmo Wi-Fi do iPhone.")
            return
        }
        state = .starting

        let token = Self.currentToken()
        let status = status
        let page = MonitorPage.html()
        let server = MonitorServer(token: token, content: .init(
            page: { page },
            status: { (try? JSONEncoder().encode(status.value)) ?? Data("{}".utf8) }
        ))
        server.onViewersChanged = { [weak self] count in self?.viewers = count }
        encoder.onFrame = { [weak server] jpeg in server?.publish(frame: jpeg) }
        self.server = server

        server.start(preferredPort: Self.preferredPort) { [weak self] result in
            guard let self, self.server === server else { return }
            switch result {
            case .success(let port):
                state = .on(url: "http://\(address):\(port)/\(token)")
                encoder.isEnabled = true
                startStatusUpdates()
            case .failure(let error):
                stop()
                state = .failed("Não foi possível abrir a conexão: \(error.localizedDescription)")
            }
        }
    }

    func stop() {
        encoder.isEnabled = false
        encoder.onFrame = nil
        statusTimer?.invalidate()
        statusTimer = nil
        server?.stop()
        server = nil
        viewers = 0
        state = .off
    }

    /// Troca o código do link: o endereço antigo deixa de funcionar na hora.
    func regenerateLink() {
        let wasOn = isOn
        stop()
        Preferences.monitorToken = Self.makeToken()
        if wasOn { start() }
    }

    // MARK: - Estado enviado ao iPhone

    private func startStatusUpdates() {
        refreshStatus()
        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshStatus() }
        }
        RunLoop.main.add(timer, forMode: .common)
        statusTimer = timer
    }

    private func refreshStatus() {
        guard let statusProvider else { return }
        status.value = statusProvider()
    }

    // MARK: - Código do link

    /// O código fica guardado para o link continuar valendo entre aberturas do
    /// app (dá para salvá-lo na tela de início do iPhone).
    private static func currentToken() -> String {
        if let saved = Preferences.monitorToken, saved.count >= tokenLength { return saved }
        let token = makeToken()
        Preferences.monitorToken = token
        return token
    }

    private static let tokenLength = 10

    /// Código aleatório, sem letras e números que se confundem.
    static func makeToken() -> String {
        let alphabet = Array("abcdefghjkmnpqrstuvwxyz23456789")
        var generator = SystemRandomNumberGenerator()
        return String((0..<tokenLength).map { _ in alphabet.randomElement(using: &generator)! })
    }
}
