import Foundation
import OSLog

/// Canais de log do app. Aparecem no Console.app filtrando pelo subsistema.
enum Log {
    static let subsystem = "com.tripaulx.lente"
    static let capture = Logger(subsystem: subsystem, category: "captura")
    static let recording = Logger(subsystem: subsystem, category: "gravacao")
    static let framing = Logger(subsystem: subsystem, category: "enquadramento")
}

enum TimeFormatting {
    /// Relógio de gravação: "02:07", ou "1:02:07" acima de uma hora.
    static func clock(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded(.down)))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let secs = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%02d:%02d", minutes, secs)
    }

    /// Duração por extenso para estimativas: "45 s", "1 min", "1 min 10 s".
    static func spoken(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded()))
        let minutes = total / 60
        let secs = total % 60
        switch (minutes, secs) {
        case (0, _): return "\(secs) s"
        case (_, 0): return "\(minutes) min"
        default: return "\(minutes) min \(secs) s"
        }
    }
}

enum TextMetrics {
    /// Conta palavras separadas por espaços ou quebras de linha.
    static func wordCount(_ text: String) -> Int {
        text.split(whereSeparator: { $0.isWhitespace || $0.isNewline }).count
    }

    /// Tempo de leitura em segundos para um texto na velocidade dada.
    static func readingTime(wordCount: Int, wordsPerMinute: Double) -> TimeInterval {
        guard wordCount > 0, wordsPerMinute > 0 else { return 0 }
        return Double(wordCount) / wordsPerMinute * 60
    }
}

extension Comparable {
    func clamped(to range: ClosedRange<Self>) -> Self {
        min(max(self, range.lowerBound), range.upperBound)
    }
}
