import Foundation
import Testing
@testable import RemoteCore

@Suite("What waiting commands merge into")
struct CommandCoalescerTests {
    private final class Sent: @unchecked Sendable {
        /// Guards `commands`.
        private let lock = NSLock()
        private var commands: [RemoteCommand] = []
        var all: [RemoteCommand] { lock.withLock { commands } }
        func add(_ command: RemoteCommand) { lock.withLock { commands.append(command) } }
    }

    /// What goes out for `commands` when they all wait for one flush.
    private func sent(_ commands: [RemoteCommand], flushing: Bool = true) -> [RemoteCommand] {
        let sent = Sent()
        let coalescer = CommandCoalescer(interval: 60) { sent.add($0) }
        // Spends the one immediate send, so what follows waits.
        coalescer.enqueue(.lockScreen)
        for command in commands { coalescer.enqueue(command) }
        if flushing { coalescer.flush() }
        coalescer.stop()
        return Array(sent.all.dropFirst())
    }

    private func move(_ x: Double, _ y: Double) -> RemoteCommand { .mouseMove(to: NormalizedPoint(x: x, y: y)) }

    @Test("a fast flick arrives as the sum of its scroll steps")
    func scrollDeltasAreSummed() {
        #expect(sent([.scroll(dx: 1, dy: -2), .scroll(dx: 0.5, dy: -8), .scroll(dx: -3, dy: -16)]) == [.scroll(dx: -1.5, dy: -26)])
    }

    @Test("joystick steps are summed, apart from the scroll steps between them")
    func joystickDeltasAreSummed() {
        let out = sent([.joystickMove(dx: 2, dy: 1), .scroll(dx: 0, dy: 4), .joystickMove(dx: 3, dy: -5), .scroll(dx: 0, dy: 8)])
        #expect(out == [.joystickMove(dx: 5, dy: -4), .scroll(dx: 0, dy: 12)])
    }

    @Test("a newer pointer position takes the place of the older one, ahead of what was queued after it")
    func newerPositionKeepsTheOlderSlot() {
        #expect(sent([move(0.1, 0.2), .scroll(dx: 0, dy: 1), move(0.75, 0.5)]) == [move(0.75, 0.5), .scroll(dx: 0, dy: 1)])
    }

    @Test("a click goes out at once, behind the newest position and everything else that waited")
    func clickLandsAtTheNewestPosition() {
        let out = sent([move(0.1, 0.1), .scroll(dx: 0, dy: 3), move(0.9, 0.9), .mouseDown(button: .left)], flushing: false)
        #expect(out == [move(0.9, 0.9), .scroll(dx: 0, dy: 3), .mouseDown(button: .left)])
    }
}
