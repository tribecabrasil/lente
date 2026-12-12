import Foundation
import XCTest
@testable import Lente

/// Rolagem do teleprompter, com relógio injetado.
@MainActor
final class PrompterScrollerTests: XCTestCase {
    private let start = Date(timeIntervalSinceReferenceDate: 1_000)

    /// 140 palavras a 140 ppm = 60 segundos; texto com 1200 pontos de altura.
    private func makeScroller() -> PrompterScroller {
        let scroller = PrompterScroller(wordsPerMinute: 140, fontSize: 34)
        scroller.wordCount = 140
        scroller.contentHeight = 1200
        return scroller
    }

    private func after(_ seconds: TimeInterval) -> Date {
        start.addingTimeInterval(seconds)
    }

    func testDurationComesFromWordsPerMinute() {
        XCTAssertEqual(makeScroller().totalDuration, 60, accuracy: 0.001)
    }

    func testStoppedScrollerStaysAtTheTop() {
        let scroller = makeScroller()
        XCTAssertEqual(scroller.offset(at: after(30)), 0)
        XCTAssertFalse(scroller.isRunning)
    }

    func testOffsetAdvancesLinearly() {
        let scroller = makeScroller()
        scroller.start(at: start)
        XCTAssertEqual(scroller.progress(at: after(15)), 0.25, accuracy: 0.0001)
        XCTAssertEqual(scroller.offset(at: after(30)), 600, accuracy: 0.01)
    }

    func testProgressStopsAtTheEnd() {
        let scroller = makeScroller()
        scroller.start(at: start)
        XCTAssertEqual(scroller.progress(at: after(500)), 1)
        XCTAssertTrue(scroller.isFinished(at: after(500)))
    }

    func testPauseKeepsThePosition() {
        let scroller = makeScroller()
        scroller.start(at: start)
        scroller.pause(at: after(15))
        XCTAssertEqual(scroller.progress(at: after(40)), 0.25, accuracy: 0.0001)
        scroller.start(at: after(40))
        XCTAssertEqual(scroller.progress(at: after(55)), 0.5, accuracy: 0.0001)
    }

    func testSpeedChangeDoesNotJump() {
        let scroller = makeScroller()
        scroller.start(at: start)
        scroller.setSpeed(105, at: after(30)) // mais devagar: o roteiro inteiro passa a levar 80 s
        XCTAssertEqual(scroller.progress(at: after(30)), 0.5, accuracy: 0.0001)
        XCTAssertEqual(scroller.progress(at: after(50)), 0.75, accuracy: 0.0001)
    }

    func testSpeedIsClampedToTheAllowedRange() {
        let scroller = makeScroller()
        scroller.setSpeed(10_000)
        XCTAssertEqual(scroller.wordsPerMinute, PrompterScroller.speedRange.upperBound)
        scroller.setSpeed(1)
        XCTAssertEqual(scroller.wordsPerMinute, PrompterScroller.speedRange.lowerBound)
    }

    func testNudgeMovesByPointsAndClamps() {
        let scroller = makeScroller()
        scroller.nudge(byPoints: 300, at: start)
        XCTAssertEqual(scroller.offset(at: start), 300, accuracy: 0.01)
        scroller.nudge(byPoints: -5_000, at: start)
        XCTAssertEqual(scroller.offset(at: start), 0)
        scroller.nudge(byPoints: 5_000, at: start)
        XCTAssertEqual(scroller.offset(at: start), 1200, accuracy: 0.01)
    }

    func testRewindWhileRunningRestartsFromTheTop() {
        let scroller = makeScroller()
        scroller.start(at: start)
        scroller.rewind(at: after(30))
        XCTAssertTrue(scroller.isRunning)
        XCTAssertEqual(scroller.progress(at: after(45)), 0.25, accuracy: 0.0001)
    }

    func testToggleAfterTheEndStartsOver() {
        let scroller = makeScroller()
        scroller.start(at: start)
        scroller.toggle(at: after(500))
        XCTAssertTrue(scroller.isRunning)
        XCTAssertEqual(scroller.progress(at: after(500)), 0, accuracy: 0.0001)
    }

    func testStartAfterPausedEndGoesBackToTheTop() {
        let scroller = makeScroller()
        scroller.start(at: start)
        scroller.pause(at: after(500))
        scroller.start(at: after(600))
        XCTAssertEqual(scroller.progress(at: after(600)), 0, accuracy: 0.0001)
    }

    func testResizingTextKeepsTheSameProgress() {
        let scroller = makeScroller()
        scroller.start(at: start)
        scroller.pause(at: after(30))
        scroller.contentHeight = 2400 // fonte maior: o texto dobrou de altura
        XCTAssertEqual(scroller.offset(at: after(30)), 1200, accuracy: 0.01)
    }

    func testEmptyScriptNeverAdvances() {
        let scroller = PrompterScroller(wordsPerMinute: 140, fontSize: 34)
        scroller.start(at: start)
        XCTAssertEqual(scroller.progress(at: after(60)), 0)
    }
}

final class FormattingTests: XCTestCase {
    func testClock() {
        XCTAssertEqual(TimeFormatting.clock(0), "00:00")
        XCTAssertEqual(TimeFormatting.clock(127.9), "02:07")
        XCTAssertEqual(TimeFormatting.clock(3_727), "1:02:07")
        XCTAssertEqual(TimeFormatting.clock(-5), "00:00")
    }

    func testSpokenDuration() {
        XCTAssertEqual(TimeFormatting.spoken(45), "45 s")
        XCTAssertEqual(TimeFormatting.spoken(60), "1 min")
        XCTAssertEqual(TimeFormatting.spoken(75), "1 min 15 s")
    }

    func testWordCountIgnoresBlankLines() {
        XCTAssertEqual(TextMetrics.wordCount("Um cliente meu\n\n  captou mil leads\n"), 6)
        XCTAssertEqual(TextMetrics.wordCount("   \n\n"), 0)
    }

    func testReadingTime() {
        XCTAssertEqual(TextMetrics.readingTime(wordCount: 175, wordsPerMinute: 140), 75, accuracy: 0.001)
        XCTAssertEqual(TextMetrics.readingTime(wordCount: 0, wordsPerMinute: 140), 0)
    }

    func testClamped() {
        XCTAssertEqual(5.clamped(to: 0...3), 3)
        XCTAssertEqual((-1.5).clamped(to: 0...3), 0)
        XCTAssertEqual(2.clamped(to: 0...3), 2)
    }

    func testRecordingFileName() {
        var components = DateComponents()
        components.year = 2026
        components.month = 12
        components.day = 10
        components.hour = 13
        components.minute = 7
        components.second = 45
        let date = Calendar.current.date(from: components)!
        XCTAssertEqual(RecordingFiles.baseName(for: date), "Lente 2026-12-10 13.07.45")
    }
}

@MainActor
final class ScriptStoreTests: XCTestCase {
    func testNormalizedUnifiesLineBreaksAndTrimsLines() {
        let raw = "Primeira linha  \r\nSegunda\t\r\n\r\nTerceira\r\n\r\n"
        XCTAssertEqual(ScriptStore.normalized(raw), "Primeira linha\nSegunda\n\nTerceira")
    }

    func testReadTextDecodesUTF8File() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("lente-teste-\(UUID().uuidString).txt")
        try "Olá, câmera.\nAção!".write(to: url, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: url) }
        XCTAssertEqual(try ScriptStore.readText(at: url), "Olá, câmera.\nAção!")
    }
}
