import Foundation
import Testing
@testable import PeeringKit

struct DiagnosticLogLineTests {
    private func line(_ seconds: Double, _ message: String) -> String {
        DiagnosticLogLine.format(date: Date(timeIntervalSince1970: 1_800_000_000 + seconds), category: "session", level: "NOTICE", message: message)
    }

    @Test("an entry written by a later read than the ones after it is put back where it happened")
    func aLateLineIsPutBackInTimeOrder() {
        let written = [line(1, "Connecting"), line(3, "Connected"), line(2, "Handshaking"), line(4, "Disconnected")]
        let ordered = DiagnosticLogLine.inTimeOrder(written.joined(separator: "\n") + "\n")
        #expect(ordered == [written[0], written[2], written[1], written[3]].joined(separator: "\n") + "\n")
    }

    @Test func linesOfTheSameMillisecondKeepTheOrderTheyWereWrittenIn() {
        let written = [line(1, "second thing said"), line(1, "first thing said"), line(0.5, "earlier")]
        let ordered = DiagnosticLogLine.inTimeOrder(written.joined(separator: "\n") + "\n")
        #expect(ordered == [written[2], written[0], written[1]].joined(separator: "\n") + "\n")
    }

    @Test("a line without a time, such as one cut in half when the archive dropped its oldest text, stays after the line before it")
    func aLineWithoutATimeStaysWithItsNeighbour() {
        let written = [line(5, "later"), "half a line", line(1, "earlier")]
        let ordered = DiagnosticLogLine.inTimeOrder(written.joined(separator: "\n") + "\n")
        #expect(ordered == [written[2], written[0], written[1]].joined(separator: "\n") + "\n")
    }

    @Test func textAlreadyInOrderComesBackUnchanged() {
        let text = [line(1, "one"), line(2, "two")].joined(separator: "\n") + "\n"
        #expect(DiagnosticLogLine.inTimeOrder(text) == text)
        #expect(DiagnosticLogLine.inTimeOrder("") == "")
    }
}
