import Foundation

/// O mínimo de HTTP que o monitor precisa: entender um GET e montar respostas.
struct HTTPRequest: Equatable {
    let method: String
    /// Caminho pedido, sem a parte depois de "?".
    let path: String

    /// Separa o caminho em partes: "/abc/frame.jpg" vira ["abc", "frame.jpg"].
    var pathComponents: [String] {
        path.split(separator: "/").map(String.init)
    }

    /// Lê a primeira linha do cabeçalho ("GET /caminho HTTP/1.1").
    init?(headerData: Data) {
        guard let text = String(data: headerData, encoding: .utf8),
              let firstLine = text.components(separatedBy: "\r\n").first else { return nil }
        let parts = firstLine.split(separator: " ")
        guard parts.count >= 2 else { return nil }
        method = String(parts[0])
        let target = String(parts[1])
        path = target.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false)
            .first.map(String.init) ?? target
    }

    /// Fim do cabeçalho de uma requisição.
    static let headerTerminator = Data("\r\n\r\n".utf8)
}

enum HTTPResponse {
    static let streamBoundary = "quadro"

    /// Resposta completa, com corpo, que encerra a conexão.
    static func full(status: String = "200 OK", contentType: String, body: Data) -> Data {
        var data = head(status: status, lines: [
            "Content-Type: \(contentType)",
            "Content-Length: \(body.count)",
        ])
        data.append(body)
        return data
    }

    static func notFound() -> Data {
        full(status: "404 Not Found", contentType: "text/plain; charset=utf-8", body: Data("Não encontrado.".utf8))
    }

    static func unavailable() -> Data {
        full(status: "503 Service Unavailable", contentType: "text/plain; charset=utf-8", body: Data("Sem imagem.".utf8))
    }

    /// Abre um fluxo MJPEG: a conexão fica aberta e cada quadro chega como uma parte.
    static func streamHead() -> Data {
        head(status: "200 OK", lines: [
            "Content-Type: multipart/x-mixed-replace; boundary=\(streamBoundary)",
        ])
    }

    /// Uma parte do fluxo MJPEG com um quadro JPEG.
    static func streamPart(jpeg: Data) -> Data {
        var data = Data("--\(streamBoundary)\r\nContent-Type: image/jpeg\r\nContent-Length: \(jpeg.count)\r\n\r\n".utf8)
        data.append(jpeg)
        data.append(Data("\r\n".utf8))
        return data
    }

    private static func head(status: String, lines: [String]) -> Data {
        let all = ["HTTP/1.1 \(status)"] + lines + [
            // A imagem é ao vivo e particular: nada de cache nem de indexação.
            "Cache-Control: no-store",
            "X-Robots-Tag: noindex",
            "Connection: close",
        ]
        return Data((all.joined(separator: "\r\n") + "\r\n\r\n").utf8)
    }
}
