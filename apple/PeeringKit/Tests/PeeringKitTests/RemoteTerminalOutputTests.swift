import Foundation
import RemoteCore
import Testing

@testable import PeeringKit

@Suite("What a shell's output does to the terminal that holds it")
struct RemoteTerminalOutputTests {
    private func terminal() -> RemoteTerminal {
        RemoteTerminal(id: UUID(), name: "zsh", isRunning: true)
    }

    private func text(of terminal: RemoteTerminal) -> String {
        terminal.screen.visible.joined(separator: "\n")
    }

    @Test("chunks are kept in the order they arrived")
    func outputKeepsItsOrder() {
        var terminal = terminal()
        terminal.receive(Data("one ".utf8))
        terminal.receive(Data("two ".utf8))
        terminal.receive(Data("three".utf8))

        #expect(terminal.output == Data("one two three".utf8))
    }

    @Test("a character cut across two chunks is whole again once both have arrived")
    func aSplitCharacterIsJoined() {
        let bytes = Array("caf\u{e9}".utf8)
        var terminal = terminal()
        terminal.receive(Data(bytes.dropLast()))
        terminal.receive(Data(bytes.suffix(1)))

        #expect(text(of: terminal).contains("caf\u{e9}"))
    }

    @Test("a shell that says something is no longer waiting for an answer and no longer failed")
    func outputClearsAttentionAndFailure() {
        var terminal = terminal()
        terminal.attention = .password
        terminal.failure = "Exited with status 1"
        terminal.receive(Data("$ ".utf8))

        #expect(terminal.attention == nil)
        #expect(terminal.failure == nil)
        #expect(terminal.state == .running)
    }

    @Test("an empty chunk still counts as the shell answering")
    func anEmptyChunkClearsAttention() {
        var terminal = terminal()
        terminal.attention = .confirmation
        terminal.receive(Data())

        #expect(terminal.attention == nil)
        #expect(terminal.state == .starting)
    }

    @Test("output does not restart a shell that has exited")
    func outputAfterExitLeavesItStopped() {
        var terminal = terminal()
        terminal.isRunning = false
        terminal.receive(Data("logout".utf8))

        #expect(!terminal.isRunning)
        #expect(terminal.state == .stopped)
    }

    @Test("output past the limit is kept until it has also run past the slack")
    func outputWithinTheSlackIsKeptWhole() {
        var terminal = terminal()
        terminal.receive(Data(repeating: 0x61, count: 12), limit: 8, slack: 4)

        #expect(terminal.output.count == 12)
    }

    @Test("output past limit and slack is cut back to the newest bytes the limit allows")
    func outputPastTheSlackIsCutToTheLimit() {
        var terminal = terminal()
        terminal.receive(Data("0123456789".utf8), limit: 8, slack: 4)
        terminal.receive(Data("abc".utf8), limit: 8, slack: 4)

        #expect(terminal.output == Data("56789abc".utf8))
        #expect(terminal.output.startIndex == 0, "rebuilt, so the bytes dropped are not kept alive behind it")
    }

    @Test("a screen already drawn keeps advancing after its history was cut")
    func theScreenFollowsOutputAcrossACut() {
        var terminal = terminal()
        for chunk in ["first\r\n", "second\r\n", "third"] {
            terminal.receive(Data(chunk.utf8), limit: 8, slack: 4)
            _ = terminal.screen
        }

        #expect(terminal.output == Data("d\r\nthird".utf8))
        #expect(Array(terminal.screen.visible.prefix(3)) == ["first", "second", "third"])
    }

    @Test("a shell keeps half a megabyte of output, with 64 KB of slack before it is cut")
    func theRealLimits() {
        var terminal = terminal()
        terminal.receive(Data(repeating: 0x61, count: 512 * 1024 + 64 * 1024))
        #expect(terminal.output.count == 576 * 1024)

        terminal.receive(Data([0x62]))
        #expect(terminal.output.count == 512 * 1024)
        #expect(terminal.output.last == 0x62)
    }
}
