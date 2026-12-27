import Foundation
import Testing
@testable import RemoteCore

struct DirectInputTests {
    @Test func theSecondCopyOfAClickIsDroppedWhicheverPathDeliveredFirst() {
        var filter = DuplicateInputFilter()
        let down = RemoteCommand.mouseDown(button: .left)
        let results = [
            filter.shouldApply(down, from: .direct, now: 1),
            filter.shouldApply(down, from: .control, now: 1.1),
            filter.shouldApply(down, from: .control, now: 2),
            filter.shouldApply(down, from: .direct, now: 2.1)
        ]
        #expect(results == [true, false, true, false])
    }

    @Test func aCopyWhoseTwinWasLostDoesNotSwallowTheNextCommand() {
        var filter = DuplicateInputFilter()
        let key = RemoteCommand.keyDown(keyCode: 0, modifiers: [])
        let results = [
            filter.shouldApply(key, from: .control, now: 1),
            filter.shouldApply(key, from: .direct, now: 2),
            filter.shouldApply(key, from: .control, now: 2.1)
        ]
        #expect(results == [true, false, true])
    }

    @Test func movementIsNeverFiltered() {
        var filter = DuplicateInputFilter()
        let move = RemoteCommand.mouseMove(to: NormalizedPoint(x: 0.1, y: 0.1))
        let results = [filter.shouldApply(move, from: .direct, now: 1), filter.shouldApply(move, from: .control, now: 1)]
        #expect(results == [true, true])
    }

    @Test func olderSequencesAreRefusedAndWrapAroundIsNewer() {
        var order = DirectInputOrder()
        let results = [order.accepts(5), order.accepts(5), order.accepts(4), order.accepts(6)]
        #expect(results == [true, false, false, true])

        var wrapping = DirectInputOrder()
        let last: UInt32 = 4_294_967_295
        let first: UInt32 = 0
        let accepted = wrapping.accepts(last)
        let wrapped = wrapping.accepts(first)
        #expect(accepted)
        #expect(wrapped)
    }
}
