import Foundation
import RemoteCore
import Testing

@testable import PeeringKit

@Suite("What a shell's news changes, and what it leaves to be said")
struct TerminalRosterNewsTests {
    private typealias Announcement = TerminalRoster.Announcement

    private let first = UUID()
    private let second = UUID()
    private let browser = UUID()

    private func roster() -> TerminalRoster {
        var roster = TerminalRoster()
        _ = roster.handle(.listed([
            TerminalSessionInfo(id: first, name: "build", isRunning: true),
            TerminalSessionInfo(id: second, name: "logs", isRunning: true),
        ]))
        return roster
    }

    @Test("a shell that needs an answer is marked, put in front, noted and announced by name")
    func attentionMarksAndSelectsTheShell() {
        var roster = roster()
        let effects = roster.handle(.attention(id: second, kind: .password, message: "Password needed"))

        #expect(roster.terminals[1].attention == .password)
        #expect(roster.terminals[1].state == .attention(.password))
        #expect(roster.selectedID == second)
        #expect(effects == [
            .note(.said("Password needed")),
            .announce(Announcement(kind: .needsAttention, note: .said("Password needed"), terminalID: second, terminalName: "logs")),
        ])
    }

    @Test("attention for a shell the phone does not hold still moves the selection to it, and is announced without a name")
    func attentionForAnUnknownShellStillSelectsIt() {
        let unknown = UUID()
        var roster = roster()
        let effects = roster.handle(.attention(id: unknown, kind: .confirmation, message: "Continue?"))

        #expect(roster.terminals.allSatisfy { $0.attention == nil })
        #expect(roster.selectedID == unknown)
        #expect(effects == [
            .note(.said("Continue?")),
            .announce(Announcement(kind: .needsAttention, note: .said("Continue?"), terminalID: unknown, terminalName: nil)),
        ])
    }

    @Test("a finished command is named by the command, and changes nothing the roster holds")
    func aFinishedCommandIsNamedByItsCommand() {
        let roster = roster()
        let effects = roster.commandFinished(in: second, command: "make", duration: 4, exitStatus: 0)
        let note = TerminalRoster.Note.finished(.command("make"), duration: 4)

        #expect(effects == [
            .note(note),
            .announce(Announcement(kind: .finishedWork, note: note, terminalID: second, terminalName: "logs")),
        ])
    }

    @Test("a command that failed is explained first, then noted and announced")
    func aFailedCommandIsExplainedFirst() {
        let effects = roster().commandFinished(in: first, command: "make", duration: 61, exitStatus: 2)
        let note = TerminalRoster.Note.finished(.command("make"), duration: 61)

        #expect(effects == [
            .explainFailure(terminalID: first, command: "make", exitStatus: 2),
            .note(note),
            .announce(Announcement(kind: .finishedWork, note: note, terminalID: first, terminalName: "build")),
        ])
    }

    @Test("without a command the finish is named by its shell, and without the shell by nothing")
    func aFinishWithoutACommandIsNamedByItsShell() {
        let unknown = UUID()
        let roster = roster()

        #expect(roster.commandFinished(in: first, command: nil, duration: 9, exitStatus: 0).first
            == .note(.finished(.terminal(name: "build"), duration: 9)))
        #expect(roster.commandFinished(in: unknown, command: nil, duration: 9, exitStatus: 1) == [
            .note(.finished(.unnamed, duration: 9)),
            .announce(Announcement(
                kind: .finishedWork, note: .finished(.unnamed, duration: 9), terminalID: unknown, terminalName: nil
            )),
        ])
    }

    @Test("a shell that exits badly stops and shows the sentence it was given")
    func aBadExitStopsAndFails() {
        var roster = roster()
        let effects = roster.handle(.exited(id: first, status: 127, failure: "Exited with status 127"))

        #expect(!roster.terminals[0].isRunning)
        #expect(roster.terminals[0].failure == "Exited with status 127")
        #expect(roster.terminals[0].state == .failed("Exited with status 127"))
        #expect(roster.terminals[1].isRunning)
        #expect(effects == [.note(.exited(status: 127))])
    }

    @Test("a clean exit stops the shell and takes an earlier failure with it")
    func aCleanExitClearsAFailure() {
        var roster = roster()
        roster.terminals[0].failure = "That is too much to paste into a terminal at once."
        let effects = roster.handle(.exited(id: first, status: 0, failure: "Exited with status 0"))

        #expect(roster.terminals[0].failure == nil)
        #expect(roster.terminals[0].state == .stopped)
        #expect(effects == [.note(.exited(status: 0))])
    }

    @Test("a shell that exits while it waited for an answer keeps that mark, which outranks its having stopped")
    func anExitLeavesAttentionStanding() {
        var roster = roster()
        _ = roster.handle(.attention(id: first, kind: .password, message: "Password needed"))
        _ = roster.handle(.exited(id: first, status: 1, failure: "Exited with status 1"))

        #expect(roster.terminals[0].attention == .password)
        #expect(roster.terminals[0].state == .attention(.password))
    }

    @Test("an exit keeps the shell in the list and in front, with what it printed")
    func anExitKeepsTheShell() {
        var roster = roster()
        roster.terminals[0].receive(Data("done".utf8))
        _ = roster.handle(.exited(id: first, status: 0, failure: ""))

        #expect(roster.terminals.map(\.id) == [first, second])
        #expect(roster.selectedID == first)
        #expect(roster.terminals[0].output == Data("done".utf8))
    }

    @Test("an exit for a shell the phone does not hold is only noted")
    func anExitOfAnUnknownShellIsOnlyNoted() {
        var roster = roster()
        let effects = roster.handle(.exited(id: UUID(), status: 1, failure: "Exited with status 1"))

        #expect(roster.terminals.allSatisfy { $0.isRunning && $0.failure == nil })
        #expect(effects == [.note(.exited(status: 1))])
    }

    @Test("a failure naming a held shell is that shell's: it fails, its pending folders fail, and no create is answered")
    func aFailureOfAHeldShell() {
        var roster = roster()
        roster.pendingCreates.sent(TerminalCreateQueue.Intent(command: "claude"))
        let effects = roster.handle(.failed(id: second, message: "The shell stopped answering", browserID: browser))

        #expect(roster.terminals[1].failure == "The shell stopped answering")
        #expect(roster.terminals[1].isRunning)
        #expect(roster.terminals[0].failure == nil)
        #expect(roster.pendingCreates.answered() == TerminalCreateQueue.Intent(command: "claude"))
        #expect(effects == [
            .failPendingBrowsing(terminalID: second, message: "The shell stopped answering"),
            .note(.failed(message: "The shell stopped answering")),
        ])
    }

    @Test("a failure naming no shell answers the oldest create, so the next shell does not inherit its command")
    func aFailureNamingNoShellAnswersACreate() {
        var roster = roster()
        roster.pendingCreates.sent(TerminalCreateQueue.Intent(command: "claude"))
        roster.pendingCreates.sent(TerminalCreateQueue.Intent(directory: "/projects"))
        let effects = roster.handle(.failed(id: nil, message: "No more shells", browserID: browser))

        #expect(roster.terminals.allSatisfy { $0.failure == nil })
        #expect(effects == [.note(.failed(message: "No more shells"))])

        let next = UUID()
        #expect(roster.handle(.created(TerminalSessionInfo(id: next, name: "zsh", isRunning: true))) == [
            .note(.opened(name: "zsh")),
            .enter(directory: "/projects", terminalID: next),
        ])
    }

    @Test("a failure naming a shell the phone was never told of answers a create, and its folders still fail")
    func aFailureOfAnUnknownShellAnswersACreate() {
        let unknown = UUID()
        var roster = roster()
        roster.pendingCreates.sent(TerminalCreateQueue.Intent(command: "claude"))
        let effects = roster.handle(.failed(id: unknown, message: "Could not start", browserID: browser))

        #expect(roster.pendingCreates == TerminalCreateQueue())
        #expect(effects == [
            .failPendingBrowsing(terminalID: unknown, message: "Could not start"),
            .note(.failed(message: "Could not start")),
        ])
    }

    @Test("a failure of the file browser's own shell is not the answer to a create")
    func aFailureOfTheBrowserShellKeepsTheCreate() {
        var roster = roster()
        roster.pendingCreates.sent(TerminalCreateQueue.Intent(command: "claude"))
        let effects = roster.handle(.failed(id: browser, message: "Not allowed", browserID: browser))

        #expect(roster.pendingCreates.answered() == TerminalCreateQueue.Intent(command: "claude"))
        #expect(effects == [
            .failPendingBrowsing(terminalID: browser, message: "Not allowed"),
            .note(.failed(message: "Not allowed")),
        ])
    }

    @Test("a failure does not move the selection or take the shell out of the list")
    func aFailureKeepsTheShell() {
        var roster = roster()
        _ = roster.handle(.failed(id: second, message: "Broken", browserID: browser))

        #expect(roster.terminals.map(\.id) == [first, second])
        #expect(roster.selectedID == first)
    }
}
