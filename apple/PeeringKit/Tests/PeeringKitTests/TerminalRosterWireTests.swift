import Foundation
import RemoteCore
import Testing

@testable import PeeringKit

@Suite("What each of the Mac's terminal events asks of the shells")
struct TerminalRosterWireTests {
    private typealias Step = TerminalRoster.Step

    private let shell = UUID()
    private let browser = UUID()

    private func step(for event: TerminalEvent) -> Step? {
        TerminalRoster.step(for: event, browserID: browser) { "ended with \($0)" }
    }

    private func roster() -> TerminalRoster {
        var roster = TerminalRoster()
        _ = roster.handle(.listed([TerminalSessionInfo(id: shell, name: "build", isRunning: true)]))
        return roster
    }

    @Test("a listing, a new shell and a new name move the roster with what the Mac sent")
    func listingsAndNamesMoveTheRoster() {
        let info = TerminalSessionInfo(id: shell, name: "build", isRunning: true)

        #expect(step(for: .snapshot([info])) == .move(.listed([info])))
        #expect(step(for: .created(info)) == .move(.created(info)))
        #expect(step(for: .renamed(info)) == .move(.renamed(info)))
    }

    @Test("a raised hand and a closed shell move the roster")
    func attentionAndClosingMoveTheRoster() {
        #expect(
            step(for: .attention(sessionID: shell, kind: .password, message: "Password needed"))
                == .move(.attention(id: shell, kind: .password, message: "Password needed"))
        )
        #expect(step(for: .closed(sessionID: shell)) == .move(.closed(id: shell)))
    }

    @Test("an exit carries the sentence the caller words for its status")
    func anExitIsWordedByTheCaller() {
        #expect(step(for: .exited(sessionID: shell, status: 3)) == .move(.exited(id: shell, status: 3, failure: "ended with 3")))
    }

    @Test("a failure is told which shell is the file browser's, with or without a shell of its own")
    func aFailureNamesTheBrowsersShell() {
        #expect(
            step(for: .failed(sessionID: shell, message: "No such shell"))
                == .move(.failed(id: shell, message: "No such shell", browserID: browser))
        )
        #expect(
            step(for: .failed(sessionID: nil, message: "Could not start"))
                == .move(.failed(id: nil, message: "Could not start", browserID: browser))
        )
    }

    @Test("output and a finished command are steps of their own, not roster events")
    func outputAndAFinishedCommandAreNotRosterEvents() {
        let bytes = Data("done\n".utf8)

        #expect(step(for: .output(sessionID: shell, data: bytes)) == .output(id: shell, data: bytes))
        #expect(
            step(for: .commandFinished(sessionID: shell, command: "make", duration: 4, exitStatus: 2))
                == .commandFinished(id: shell, command: "make", duration: 4, exitStatus: 2)
        )
    }

    @Test("the installed agents and every answer about files ask nothing of the shells")
    func whatIsNotAboutShellsIsNoStep() {
        let others: [TerminalEvent] = [
            .agents(installed: ["claude"]),
            .fileMatches(sessionID: shell, query: "read", matches: []),
            .directory(sessionID: shell, path: "/work", entries: [], truncated: false),
            .fileContents(sessionID: shell, path: "/work/a", kind: .text, offset: 0, totalBytes: 0, data: Data(), isLast: true),
            .fileRange(sessionID: shell, path: "/work/a", offset: 0, totalBytes: 0, data: Data()),
            .archiveReady(sessionID: shell, folder: "/work", archivePath: "/tmp/work.zip", totalBytes: 1),
            .transferFailure(sessionID: shell, path: "/work/a", message: "gone"),
            .browseFailure(sessionID: shell, path: "/work", message: "denied"),
            .wroteFile(sessionID: shell, path: "/work/a", totalBytes: 1),
            .writeFailure(sessionID: shell, path: "/work/a", message: "full"),
            .fileOperationDone(sessionID: shell, path: "/work/a", note: "Deleted a"),
            .fileOperationFailure(sessionID: shell, path: "/work/a", message: "busy"),
        ]

        for event in others { #expect(step(for: event) == nil) }
    }

    @Test("taking output appends it to its shell in place and leaves nothing to do")
    func takingOutputAppendsItInPlace() {
        var roster = roster()
        _ = roster.handle(.attention(id: shell, kind: .confirmation, message: "Continue?"))

        let effects = roster.take(.output(id: shell, data: Data("yes\n".utf8)))

        #expect(effects.isEmpty)
        #expect(roster.terminals.first?.output == Data("yes\n".utf8))
        #expect(roster.terminals.first?.attention == nil)
    }

    @Test("output for a shell the phone does not hold changes nothing")
    func outputForAnUnknownShellIsDropped() {
        var roster = roster()

        let effects = roster.take(.output(id: UUID(), data: Data("stray".utf8)))

        #expect(effects.isEmpty)
        #expect(roster.terminals.map(\.output) == [Data()])
    }

    @Test("taking a finished command says what the roster says of it and moves nothing")
    func takingAFinishedCommandOnlySpeaks() {
        var roster = roster()
        let said = roster.commandFinished(in: shell, command: "make", duration: 4, exitStatus: 2)

        let effects = roster.take(.commandFinished(id: shell, command: "make", duration: 4, exitStatus: 2))

        #expect(effects == said)
        #expect(effects.first == .explainFailure(terminalID: shell, command: "make", exitStatus: 2))
        #expect(roster.terminals.map(\.id) == [shell])
    }

    @Test("taking a move is handling its event")
    func takingAMoveHandlesTheEvent() {
        var roster = roster()

        let effects = roster.take(.move(.closed(id: shell)))

        #expect(roster.terminals.isEmpty)
        #expect(effects == [.forgetBrowsing(terminalID: shell), .note(.closed(name: "build"))])
    }
}
