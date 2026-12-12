import AppKit

/// Onde e com que nome os vídeos são salvos.
enum RecordingFiles {
    static let fileExtension = "mp4"

    /// ~/Movies/Lente (Filmes › Lente no Finder).
    static var folder: URL {
        let movies = FileManager.default.urls(for: .moviesDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Movies", isDirectory: true)
        return movies.appendingPathComponent("Lente", isDirectory: true)
    }

    /// "Lente 2026-12-10 13.07.45", sem extensão.
    static func baseName(for date: Date) -> String {
        "Lente " + formatter.string(from: date)
    }

    /// Cria a pasta se preciso e devolve um caminho que ainda não existe.
    static func nextURL(now: Date = Date()) throws -> URL {
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)

        let base = baseName(for: now)
        var url = folder.appendingPathComponent(base).appendingPathExtension(fileExtension)
        var copy = 2
        while fileManager.fileExists(atPath: url.path) {
            url = folder.appendingPathComponent("\(base) (\(copy))").appendingPathExtension(fileExtension)
            copy += 1
        }
        return url
    }

    static func revealInFinder(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    static func openFolder() {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        NSWorkspace.shared.open(folder)
    }

    private static let formatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH.mm.ss"
        return formatter
    }()
}
