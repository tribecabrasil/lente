import AppKit
import Observation
import UniformTypeIdentifiers

/// Guarda o roteiro: texto atual, persistência e importação.
@MainActor
@Observable
final class ScriptStore {
    var text: String {
        didSet { Preferences.scriptText = text }
    }

    init() {
        text = Preferences.scriptText ?? Self.welcomeText
    }

    var wordCount: Int { TextMetrics.wordCount(text) }

    var isEmpty: Bool {
        text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func estimatedDuration(wordsPerMinute: Double) -> TimeInterval {
        TextMetrics.readingTime(wordCount: wordCount, wordsPerMinute: wordsPerMinute)
    }

    // MARK: - Importação

    func load(from url: URL) throws {
        text = try Self.readText(at: url)
    }

    /// Abre o seletor de arquivos e carrega um roteiro em texto puro.
    /// - Returns: mensagem de erro, ou `nil` se deu certo ou a pessoa cancelou.
    func chooseFile() -> String? {
        let panel = NSOpenPanel()
        panel.title = "Abrir roteiro"
        panel.prompt = "Abrir"
        panel.allowedContentTypes = [.plainText, .text]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        do {
            try load(from: url)
            return nil
        } catch {
            return "Não foi possível abrir o roteiro: \(error.localizedDescription)"
        }
    }

    /// Substitui o roteiro pelo texto da área de transferência, se houver.
    @discardableResult
    func pasteFromClipboard() -> Bool {
        guard let pasted = NSPasteboard.general.string(forType: .string),
              !pasted.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        text = Self.normalized(pasted)
        return true
    }

    func clear() {
        text = ""
    }

    // MARK: - Leitura de arquivo

    /// Lê o arquivo tentando as codificações mais comuns.
    static func readText(at url: URL) throws -> String {
        let data = try Data(contentsOf: url)
        let encodings: [String.Encoding] = [.utf8, .utf16, .isoLatin1, .macOSRoman]
        for encoding in encodings {
            if let decoded = String(data: data, encoding: encoding) {
                return normalized(decoded)
            }
        }
        throw CocoaError(.fileReadUnknownStringEncoding)
    }

    /// Uniformiza quebras de linha e remove espaços sobrando no fim das linhas.
    static func normalized(_ raw: String) -> String {
        raw.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { line -> String in
                var trimmed = Substring(line)
                while let last = trimmed.last, last == " " || last == "\t" {
                    trimmed.removeLast()
                }
                return String(trimmed)
            }
            .joined(separator: "\n")
            .trimmingCharacters(in: .newlines)
    }

    static let welcomeText = """
    Este é o seu teleprompter.

    Clique no lápis, no canto de cima, para colar ou abrir o seu roteiro.

    A barra de espaço começa e pausa a rolagem.

    O sinal lá no topo fica verde quando o seu rosto está enquadrado.

    Quando estiver pronto, aperte o botão vermelho e olhe para a lente.
    """
}
