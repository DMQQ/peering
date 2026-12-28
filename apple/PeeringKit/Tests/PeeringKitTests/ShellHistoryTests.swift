import Foundation
import Testing

@testable import PeeringKit

@Suite("A shell keeps the newest of what it printed, and only the end of it once it has exited")
struct ShellHistoryTests {
    private func history() -> ShellHistory {
        ShellHistory(maximumBytes: 10, slackBytes: 4, exitedBytes: 3)
    }

    @Test func whatFitsIsKeptWhole() {
        var history = history()
        history.append(Data("hello ".utf8))
        history.append(Data("world".utf8))

        #expect(history.bytes == Data("hello world".utf8))
    }

    /// Up to the slack nothing is cut, so the cut is not paid for on every read from the shell.
    @Test func growingIntoTheSlackCutsNothing() {
        var history = history()
        history.append(Data("01234567890123".utf8))

        #expect(history.bytes.count == 14)
    }

    @Test func pastTheSlackItIsCutBackToTheNewestMaximum() {
        var history = history()
        history.append(Data("0123456789".utf8))
        history.append(Data("abcde".utf8))

        #expect(history.bytes == Data("56789abcde".utf8))
    }

    /// Kept as a slice, it would hold the whole stream alive behind a moved start index.
    @Test func whatIsLeftAfterACutStartsAtZero() {
        var history = history()
        history.append(Data("0123456789abcde".utf8))

        #expect(history.bytes.startIndex == 0)
        #expect(history.bytes[0] == UInt8(ascii: "5"))
    }

    @Test func anExitedShellKeepsOnlyHowItEnded() {
        var history = history()
        history.append(Data("make: done".utf8))

        history.exited()

        #expect(history.bytes == Data("one".utf8))
        #expect(history.bytes.startIndex == 0)
    }

    @Test func anExitedShellThatSaidLittleKeepsAllOfIt() {
        var history = history()
        history.append(Data("ok".utf8))

        history.exited()

        #expect(history.bytes == Data("ok".utf8))
    }
}
