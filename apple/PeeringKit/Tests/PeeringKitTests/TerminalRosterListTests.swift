import Foundation
import RemoteCore
import Testing

@testable import PeeringKit

@Suite("Which shells the phone holds, and which is in front")
struct TerminalRosterListTests {
    private typealias Intent = TerminalCreateQueue.Intent

    private let first = UUID()
    private let second = UUID()

    private func info(_ id: UUID, _ name: String = "zsh", running: Bool = true) -> TerminalSessionInfo {
        TerminalSessionInfo(id: id, name: name, isRunning: running)
    }

    private func roster(_ ids: UUID...) -> TerminalRoster {
        var roster = TerminalRoster()
        _ = roster.handle(.listed(ids.map { info($0) }))
        return roster
    }

    @Test("the first listing puts its first shell in front and asks for nothing")
    func aListingSelectsItsFirstShell() {
        var roster = TerminalRoster()
        let effects = roster.handle(.listed([info(first, "build"), info(second, "logs", running: false)]))

        #expect(roster.terminals.map(\.name) == ["build", "logs"])
        #expect(roster.terminals.map(\.isRunning) == [true, false])
        #expect(roster.selectedID == first)
        #expect(roster.newID == nil)
        #expect(effects.isEmpty)
    }

    /// The panel opens the shell this names, so one that is gone would open on nothing.
    @Test("a new shell that closes, or that the Mac no longer lists, is not left to be opened")
    func aGoneShellIsNotTheNewOne() {
        var closed = roster(first)
        _ = closed.handle(.created(info(second)))
        _ = closed.handle(.closed(id: first))
        #expect(closed.newID == second)
        _ = closed.handle(.closed(id: second))
        #expect(closed.newID == nil)

        var unlisted = roster(first)
        _ = unlisted.handle(.created(info(second)))
        _ = unlisted.handle(.listed([info(first), info(second)]))
        #expect(unlisted.newID == second)
        _ = unlisted.handle(.listed([info(first)]))
        #expect(unlisted.newID == nil)
    }

    @Test("a listing leaves the shell in front where it is while the Mac still has it")
    func aListingKeepsTheSelection() {
        var roster = roster(first, second)
        roster.selectedID = second
        _ = roster.handle(.listed([info(first), info(second)]))

        #expect(roster.selectedID == second)
    }

    @Test("a listing without the shell in front moves to its first, and an empty one to none")
    func aListingReplacesALostSelection() {
        var roster = roster(first, second)
        _ = roster.handle(.listed([info(second)]))
        #expect(roster.selectedID == second)

        _ = roster.handle(.listed([]))
        #expect(roster.terminals.isEmpty)
        #expect(roster.selectedID == nil)
    }

    @Test("a listing empties each shell and keeps its grid, so the replay that follows is laid out as it was drawn")
    func aListingReplaysOntoTheRememberedShape() {
        var roster = roster(first)
        roster.terminals[0].columns = 102
        roster.terminals[0].rows = 66
        roster.terminals[0].receive(Data("before".utf8))
        roster.terminals[0].attention = .password
        let oldFeed = roster.terminals[0].screenFeed

        _ = roster.handle(.listed([info(first)]))

        #expect(roster.terminals[0].output.isEmpty)
        #expect(roster.terminals[0].attention == nil)
        #expect(roster.terminals[0].columns == 102)
        #expect(roster.terminals[0].rows == 66)
        #expect(roster.terminals[0].screenFeed !== oldFeed, "a screen fed the old bytes would show the replay twice")

        roster.terminals[0].receive(Data("replayed".utf8))
        #expect(roster.terminals[0].screen.visible == ["replayed"])
    }

    @Test("a new shell goes to the end, in front, and is left for the panel to open")
    func aCreatedShellIsSelectedAndAnnounced() {
        var roster = roster(first)
        let effects = roster.handle(.created(info(second, "new")))

        #expect(roster.terminals.map(\.id) == [first, second])
        #expect(roster.selectedID == second)
        #expect(roster.newID == second)
        #expect(effects == [.note(.opened(name: "new"))])
    }

    @Test("a new shell is sent the folder and then the command its own request asked for")
    func aCreatedShellGetsWhatWasAskedOfIt() {
        var roster = roster(first)
        roster.pendingCreates.sent(Intent(directory: "/projects/app", command: "claude"))
        roster.pendingCreates.sent(Intent(command: "./build.sh"))

        #expect(roster.handle(.created(info(second, "new"))) == [
            .note(.opened(name: "new")),
            .enter(directory: "/projects/app", terminalID: second),
            .run(command: "claude", terminalID: second),
        ])

        let third = UUID()
        #expect(roster.handle(.created(info(third, "next"))) == [
            .note(.opened(name: "next")),
            .run(command: "./build.sh", terminalID: third),
        ])
        #expect(roster.pendingCreates == TerminalCreateQueue())
    }

    @Test("a shell the Mac reports twice is held once, as the newest report has it")
    func aShellCreatedTwiceIsHeldOnce() {
        var roster = roster(first, second)
        roster.terminals[0].receive(Data("old".utf8))
        _ = roster.handle(.created(info(first, "again")))

        #expect(roster.terminals.map(\.id) == [second, first])
        #expect(roster.terminals[1].name == "again")
        #expect(roster.terminals[1].output.isEmpty)
    }

    @Test("a rename changes the name and nothing else")
    func aRenameKeepsEverythingElse() {
        var roster = roster(first, second)
        roster.terminals[1].receive(Data("ls".utf8))
        roster.terminals[1].attention = .confirmation
        let effects = roster.handle(.renamed(info(second, "deploy", running: false)))

        #expect(roster.terminals.map(\.name) == ["zsh", "deploy"])
        #expect(roster.terminals[1].output == Data("ls".utf8))
        #expect(roster.terminals[1].attention == .confirmation)
        #expect(roster.terminals[1].isRunning, "a rename carries the shell's state and it is not read")
        #expect(roster.selectedID == first)
        #expect(effects.isEmpty)
    }

    @Test("a rename of a shell the phone does not hold adds nothing")
    func aRenameOfAnUnknownShellIsDropped() {
        var roster = roster(first)
        let effects = roster.handle(.renamed(info(second, "ghost")))

        #expect(roster.terminals.map(\.id) == [first])
        #expect(effects.isEmpty)
    }

    @Test("closing the shell in front moves to the first one left, forgets its files and says so by name")
    func closingTheSelectedShellSelectsTheFirst() {
        let third = UUID()
        var roster = roster(first, second, third)
        roster.selectedID = third
        _ = roster.handle(.renamed(info(third, "logs")))
        let effects = roster.handle(.closed(id: third))

        #expect(roster.terminals.map(\.id) == [first, second])
        #expect(roster.selectedID == first)
        #expect(effects == [.forgetBrowsing(terminalID: third), .note(.closed(name: "logs"))])
    }

    @Test("closing another shell leaves the one in front alone")
    func closingABackgroundShellKeepsTheSelection() {
        var roster = roster(first, second)
        _ = roster.handle(.closed(id: second))

        #expect(roster.terminals.map(\.id) == [first])
        #expect(roster.selectedID == first)
    }

    @Test("closing the last shell leaves none in front")
    func closingTheLastShellClearsTheSelection() {
        var roster = roster(first)
        _ = roster.handle(.closed(id: first))

        #expect(roster.terminals.isEmpty)
        #expect(roster.selectedID == nil)
    }

    @Test("a close for a shell the phone does not hold still forgets its files, and has no name to say")
    func closingAnUnknownShell() {
        var roster = roster(first)
        let effects = roster.handle(.closed(id: second))

        #expect(roster.terminals.map(\.id) == [first])
        #expect(roster.selectedID == first)
        #expect(effects == [.forgetBrowsing(terminalID: second), .note(.closed(name: nil))])
    }
}
