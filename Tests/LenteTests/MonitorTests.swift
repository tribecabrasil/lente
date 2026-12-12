import AppKit
import XCTest
@testable import Lente

/// O monitor no iPhone, testado de verdade: o servidor sobe numa porta livre
/// e as requisições são feitas como o Safari faria.
final class MonitorServerTests: XCTestCase {
    private let token = "codigoteste"
    private var server: MonitorServer!
    private var port: UInt16 = 0

    override func setUp() async throws {
        server = MonitorServer(token: token, content: .init(
            page: { Data("<html>pagina do monitor</html>".utf8) },
            status: { Data("{\"framing\":\"good\"}".utf8) }
        ))
        port = try await withCheckedThrowingContinuation { continuation in
            server.start(preferredPort: 0) { continuation.resume(with: $0) }
        }
    }

    override func tearDown() {
        server.stop()
    }

    private func get(_ path: String) async throws -> (body: Data, response: HTTPURLResponse) {
        let url = try XCTUnwrap(URL(string: "http://127.0.0.1:\(port)\(path)"))
        var request = URLRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        let (data, response) = try await URLSession.shared.data(for: request)
        return (data, try XCTUnwrap(response as? HTTPURLResponse))
    }

    func testServesThePageOnlyWithTheSecretCode() async throws {
        let page = try await get("/\(token)")
        XCTAssertEqual(page.response.statusCode, 200)
        XCTAssertEqual(String(data: page.body, encoding: .utf8), "<html>pagina do monitor</html>")
        XCTAssertEqual(page.response.value(forHTTPHeaderField: "Cache-Control"), "no-store")

        for path in ["/", "/outrocodigo", "/outrocodigo/frame.jpg", "/\(token)x", "/\(token)/segredo.txt"] {
            let wrong = try await get(path)
            XCTAssertEqual(wrong.response.statusCode, 404, path)
        }
    }

    func testStatusIsJSON() async throws {
        let status = try await get("/\(token)/status.json?123")
        XCTAssertEqual(status.response.statusCode, 200)
        XCTAssertEqual(status.response.value(forHTTPHeaderField: "Content-Type"), "application/json")
        XCTAssertEqual(String(data: status.body, encoding: .utf8), "{\"framing\":\"good\"}")
    }

    func testFrameIsUnavailableUntilTheCameraSendsOne() async throws {
        let before = try await get("/\(token)/frame.jpg")
        XCTAssertEqual(before.response.statusCode, 503)

        let jpeg = try SyntheticMedia.jpeg()
        server.publish(frame: jpeg)
        try await Task.sleep(for: .milliseconds(100))

        let after = try await get("/\(token)/frame.jpg")
        XCTAssertEqual(after.response.statusCode, 200)
        XCTAssertEqual(after.response.value(forHTTPHeaderField: "Content-Type"), "image/jpeg")
        XCTAssertEqual(after.body, jpeg)
    }

    func testOnlyGETIsAccepted() async throws {
        let url = try XCTUnwrap(URL(string: "http://127.0.0.1:\(port)/\(token)"))
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        let (_, response) = try await URLSession.shared.data(for: request)
        XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 404)
    }

    /// O fluxo ao vivo: quem conecta recebe o último quadro na hora e os
    /// seguintes conforme a câmera os produz.
    func testLiveStreamDeliversPublishedFrames() async throws {
        let jpeg = try SyntheticMedia.jpeg()
        let viewerConnected = expectation(description: "aparelho conectado")
        viewerConnected.assertForOverFulfill = false
        server.onViewersChanged = { count in if count == 1 { viewerConnected.fulfill() } }

        // A câmera continua mandando quadros enquanto o aparelho lê.
        let server = try XCTUnwrap(self.server)
        let camera = Task {
            while !Task.isCancelled {
                server.publish(frame: jpeg)
                try? await Task.sleep(for: .milliseconds(60))
            }
        }
        defer { camera.cancel() }
        try await Task.sleep(for: .milliseconds(120))

        let url = try XCTUnwrap(URL(string: "http://127.0.0.1:\(port)/\(token)/stream.mjpg"))
        var request = URLRequest(url: url)
        request.timeoutInterval = 8
        let (bytes, response) = try await URLSession.shared.bytes(for: request)
        XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 200)
        await fulfillment(of: [viewerConnected], timeout: 3)

        // O cliente HTTP do sistema entende o fluxo e entrega o JPEG inteiro.
        var received = Data()
        for try await byte in bytes {
            received.append(byte)
            if received.count >= jpeg.count, received.range(of: jpeg) != nil { break }
            if received.count > jpeg.count * 4 { break }
        }
        XCTAssertNotNil(received.range(of: jpeg), "o quadro publicado deve chegar inteiro")
    }
}

final class MonitorPartsTests: XCTestCase {
    func testRequestParsing() throws {
        let raw = Data("GET /abc123/frame.jpg?t=99 HTTP/1.1\r\nHost: 192.168.0.10:8787\r\nAccept: */*".utf8)
        let request = try XCTUnwrap(HTTPRequest(headerData: raw))
        XCTAssertEqual(request.method, "GET")
        XCTAssertEqual(request.path, "/abc123/frame.jpg")
        XCTAssertEqual(request.pathComponents, ["abc123", "frame.jpg"])
        XCTAssertNil(HTTPRequest(headerData: Data("lixo".utf8)))
    }

    func testStreamPartCarriesTheWholeJPEG() {
        let jpeg = Data([0xFF, 0xD8, 0x01, 0x02, 0xFF, 0xD9])
        let part = HTTPResponse.streamPart(jpeg: jpeg)
        let text = String(decoding: part.prefix(60), as: UTF8.self)
        XCTAssertTrue(text.hasPrefix("--\(HTTPResponse.streamBoundary)\r\nContent-Type: image/jpeg\r\nContent-Length: 6\r\n\r\n"))
        XCTAssertNotNil(part.range(of: jpeg))
    }

    /// O codificador entrega o mesmo recorte central do vídeo, reduzido.
    func testEncoderProducesAVerticalJPEGOfTheCenterCrop() throws {
        let frame = try SyntheticMedia.bandedFrame(width: 1920, height: 1080)
        let jpeg = try XCTUnwrap(MonitorFrameEncoder().encode(frame))
        let image = try XCTUnwrap(NSBitmapImageRep(data: jpeg))
        XCTAssertEqual(image.pixelsWide, 540)
        XCTAssertEqual(image.pixelsHigh, 960)

        // Só a faixa verde do centro aparece; a parte clara fica em cima.
        let top = try XCTUnwrap(image.colorAt(x: 270, y: 150)?.usingColorSpace(.sRGB))
        let bottom = try XCTUnwrap(image.colorAt(x: 270, y: 800)?.usingColorSpace(.sRGB))
        XCTAssertGreaterThan(top.greenComponent, 0.8)
        XCTAssertLessThan(top.redComponent, 0.3)
        XCTAssertLessThan(top.blueComponent, 0.3)
        XCTAssertGreaterThan(top.greenComponent, bottom.greenComponent + 0.3)
    }

    func testEncoderIsOffUntilEnabled() {
        let encoder = MonitorFrameEncoder()
        XCTAssertFalse(encoder.isEnabled)
        encoder.isEnabled = true
        XCTAssertTrue(encoder.isEnabled)
    }

    func testPageIsCompleteHTMLWithTheGuides() throws {
        let html = try XCTUnwrap(String(data: MonitorPage.html(), encoding: .utf8))
        XCTAssertTrue(html.hasPrefix("<!doctype html>"))
        XCTAssertFalse(html.contains("{{"), "todas as medidas das guias devem estar preenchidas")
        for marker in ["stream.mjpg", "frame.jpg", "status.json", "<ellipse", "noindex"] {
            XCTAssertTrue(html.contains(marker), marker)
        }
    }

    func testStatusEncodesTheFieldsThePageReads() throws {
        var status = MonitorStatus()
        status.framing = "adjust"
        status.text = "Mais para a sua esquerda"
        status.coaching = true
        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(status)) as? [String: Any]
        for field in ["framing", "text", "recording", "coaching", "placed", "ready", "advice"] {
            XCTAssertNotNil(json?[field], field)
        }
        XCTAssertEqual(json?["framing"] as? String, "adjust")
    }

    func testPrivateAddressRanges() {
        for address in ["192.168.0.12", "10.0.1.5", "172.16.4.4", "172.31.255.1"] {
            XCTAssertTrue(NetworkAddress.isPrivate(address), address)
        }
        for address in ["8.8.8.8", "172.32.0.1", "169.254.1.1", "abc", "192.168.1"] {
            XCTAssertFalse(NetworkAddress.isPrivate(address), address)
        }
    }

    @MainActor
    func testLinkCodeIsLongAndUnambiguous() {
        let first = MonitorController.makeToken()
        XCTAssertEqual(first.count, 10)
        XCTAssertTrue(first.allSatisfy { "abcdefghjkmnpqrstuvwxyz23456789".contains($0) })
        XCTAssertNotEqual(first, MonitorController.makeToken())
    }

    func testQRCodeIsGenerated() throws {
        let image = try XCTUnwrap(QRCodeView.image(for: "http://192.168.0.12:8787/abcdefghjk"))
        XCTAssertEqual(image.width, image.height)
        XCTAssertGreaterThan(image.width, 20)
    }
}
