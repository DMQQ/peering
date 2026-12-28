import Testing

@testable import PeeringKit

@Suite("A command that arrives while the pasteboard is being written waits for the write, in order")
struct ClipboardWriteHoldTests {
    private typealias Hold = ClipboardWriteHold<String>

    @Test func withNoWriteGoingOnNothingIsKept() {
        var hold = Hold()

        #expect(hold.hold("paste") == false)
        #expect(hold.takeHeld().isEmpty)
    }

    @Test func commandsBehindAWriteComeBackInTheOrderTheyArrived() {
        var hold = Hold()
        hold.writeBegan()

        #expect(hold.hold("paste") == true)
        #expect(hold.hold("return") == true)
        hold.writeFinished()

        #expect(!hold.isWriting)
        #expect(hold.takeHeld() == ["paste", "return"])
        #expect(hold.takeHeld().isEmpty)
    }

    /// Two pushes in a row: the first finishing must not let a paste through ahead of the second.
    @Test func aSecondWriteKeepsCommandsWaitingAfterTheFirstIsDone() {
        var hold = Hold()
        hold.writeBegan()
        hold.writeBegan()

        hold.writeFinished()

        #expect(hold.isWriting)
        #expect(hold.hold("paste") == true)
    }

    @Test func pastItsCapacityACommandRunsAtOnce() {
        var hold = Hold(capacity: 2)
        hold.writeBegan()

        #expect(hold.hold("one") == true)
        #expect(hold.hold("two") == true)
        #expect(hold.hold("three") == false)
        #expect(hold.takeHeld() == ["one", "two"])
    }

    /// Among the commands given back, a clipboard push begins a new write, and the ones after it wait again behind it.
    @Test func commandsRunAfterAWriteCanBeKeptAgainBehindTheNextOne() {
        var hold = Hold()
        hold.writeBegan()
        _ = hold.hold("push")
        _ = hold.hold("paste")
        hold.writeFinished()

        var ran: [String] = []
        for command in hold.takeHeld() {
            if hold.hold(command) { continue }
            ran.append(command)
            if command == "push" { hold.writeBegan() }
        }

        #expect(ran == ["push"])
        hold.writeFinished()
        #expect(hold.takeHeld() == ["paste"])
    }
}
