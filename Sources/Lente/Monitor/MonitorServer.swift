import Foundation
import Network

/// Servidor HTTP mínimo que mostra a imagem da câmera para um navegador na
/// mesma rede (o Safari do iPhone). Só responde a caminhos que começam com o
/// código secreto do link; qualquer outra coisa recebe "não encontrado".
///
/// Caminhos, todos sob `/<código>`:
/// - `/`            página do monitor
/// - `/stream.mjpg` imagem ao vivo (fluxo MJPEG)
/// - `/frame.jpg`   último quadro, para navegadores sem MJPEG
/// - `/status.json` estado do enquadramento e orientação atual
final class MonitorServer {
    /// Conteúdo fornecido por quem usa o servidor. Chamado na fila do servidor.
    struct Content {
        var page: () -> Data
        var status: () -> Data
    }

    /// Número de aparelhos vendo a imagem ao vivo. Chamado na thread principal.
    var onViewersChanged: ((Int) -> Void)?

    private let token: String
    private let content: Content
    private let queue = DispatchQueue(label: "lente.monitor.servidor", qos: .userInitiated)
    private static let maxViewers = 6
    private static let maxHeaderBytes = 16 * 1024

    // Estado abaixo: só na `queue`.
    private var listener: NWListener?
    private var viewers: [ObjectIdentifier: Viewer] = [:]
    private var latestFrame: Data?

    init(token: String, content: Content) {
        self.token = token
        self.content = content
    }

    /// Começa a escutar. Tenta a porta preferida e, se estiver ocupada, usa qualquer uma livre.
    /// - Parameter onReady: chamado na thread principal com a porta em uso, ou o erro.
    func start(preferredPort: UInt16, onReady: @escaping (Result<UInt16, Error>) -> Void) {
        queue.async { [self] in
            listen(on: preferredPort, fallBackToAnyPort: preferredPort != 0, onReady: onReady)
        }
    }

    func stop() {
        queue.async { [self] in
            listener?.cancel()
            listener = nil
            viewers.values.forEach { $0.connection.cancel() }
            viewers.removeAll()
            latestFrame = nil
            reportViewers()
        }
    }

    /// Entrega um quadro JPEG novo a quem está assistindo.
    func publish(frame: Data) {
        queue.async { [self] in
            latestFrame = frame
            for viewer in viewers.values where !viewer.isSending {
                send(frame: frame, to: viewer)
            }
        }
    }

    // MARK: - Escuta (na `queue`)

    private func listen(on port: UInt16, fallBackToAnyPort: Bool, onReady: @escaping (Result<UInt16, Error>) -> Void) {
        let parameters = NWParameters.tcp
        parameters.allowLocalEndpointReuse = true
        do {
            let endpointPort = NWEndpoint.Port(rawValue: port) ?? .any
            let listener = try NWListener(using: parameters, on: endpointPort)
            listener.newConnectionHandler = { [weak self] connection in self?.accept(connection) }
            listener.stateUpdateHandler = { [weak self, weak listener] state in
                switch state {
                case .ready:
                    let active = listener?.port?.rawValue ?? port
                    DispatchQueue.main.async { onReady(.success(active)) }
                case .failed(let error):
                    listener?.cancel()
                    if fallBackToAnyPort {
                        self?.listen(on: 0, fallBackToAnyPort: false, onReady: onReady)
                    } else {
                        DispatchQueue.main.async { onReady(.failure(error)) }
                    }
                default:
                    break
                }
            }
            self.listener = listener
            listener.start(queue: queue)
        } catch {
            DispatchQueue.main.async { onReady(.failure(error)) }
        }
    }

    private func accept(_ connection: NWConnection) {
        connection.stateUpdateHandler = { [weak self, weak connection] state in
            guard let self, let connection else { return }
            switch state {
            case .failed, .cancelled: removeViewer(for: connection)
            default: break
            }
        }
        connection.start(queue: queue)
        readRequest(from: connection, buffer: Data())
    }

    private func readRequest(from connection: NWConnection, buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 4096) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            var buffer = buffer
            if let data { buffer.append(data) }

            if let end = buffer.range(of: HTTPRequest.headerTerminator) {
                respond(to: HTTPRequest(headerData: buffer.subdata(in: 0..<end.lowerBound)), on: connection)
            } else if isComplete || error != nil || buffer.count > Self.maxHeaderBytes {
                connection.cancel()
            } else {
                readRequest(from: connection, buffer: buffer)
            }
        }
    }

    // MARK: - Respostas (na `queue`)

    private func respond(to request: HTTPRequest?, on connection: NWConnection) {
        guard let request, request.method == "GET",
              let first = request.pathComponents.first, first == token else {
            return finish(connection, with: HTTPResponse.notFound())
        }
        switch request.pathComponents.dropFirst().first {
        case nil:
            finish(connection, with: HTTPResponse.full(contentType: "text/html; charset=utf-8", body: content.page()))
        case "status.json":
            finish(connection, with: HTTPResponse.full(contentType: "application/json", body: content.status()))
        case "frame.jpg":
            if let latestFrame {
                finish(connection, with: HTTPResponse.full(contentType: "image/jpeg", body: latestFrame))
            } else {
                finish(connection, with: HTTPResponse.unavailable())
            }
        case "stream.mjpg":
            addViewer(connection)
        default:
            finish(connection, with: HTTPResponse.notFound())
        }
    }

    /// Envia a resposta e fecha a conexão.
    private func finish(_ connection: NWConnection, with response: Data) {
        connection.send(content: response, completion: .contentProcessed { _ in
            connection.cancel()
        })
    }

    private func addViewer(_ connection: NWConnection) {
        guard viewers.count < Self.maxViewers else {
            return finish(connection, with: HTTPResponse.unavailable())
        }
        let viewer = Viewer(connection: connection)
        viewers[ObjectIdentifier(connection)] = viewer
        reportViewers()

        viewer.isSending = true
        connection.send(content: HTTPResponse.streamHead(), completion: .contentProcessed { [weak self] error in
            guard let self else { return }
            viewer.isSending = false
            if error != nil { return connection.cancel() }
            if let latestFrame { send(frame: latestFrame, to: viewer) }
        })
    }

    /// Se o aparelho ainda está recebendo o quadro anterior, este é pulado: melhor
    /// perder um quadro que acumular atraso.
    private func send(frame: Data, to viewer: Viewer) {
        viewer.isSending = true
        viewer.connection.send(content: HTTPResponse.streamPart(jpeg: frame), completion: .contentProcessed { error in
            viewer.isSending = false
            if error != nil { viewer.connection.cancel() }
        })
    }

    private func removeViewer(for connection: NWConnection) {
        guard viewers.removeValue(forKey: ObjectIdentifier(connection)) != nil else { return }
        reportViewers()
    }

    private func reportViewers() {
        let count = viewers.count
        DispatchQueue.main.async { [weak self] in
            self?.onViewersChanged?(count)
        }
    }

    private final class Viewer {
        let connection: NWConnection
        var isSending = false

        init(connection: NWConnection) {
            self.connection = connection
        }
    }
}
