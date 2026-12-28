import Foundation
import Testing

@testable import PeeringKit

/// Timed: a value let go under the lock would not fail the last test, it would stop it.
@Suite("What a dial's wire is feeding is given to that dial only", .timeLimit(.minutes(1)))
struct DialBoundTests {
    private final class Player: Sendable {
        let name: String
        let onRelease: @Sendable () -> Void

        init(_ name: String, onRelease: @escaping @Sendable () -> Void = {}) {
            self.name = name
            self.onRelease = onRelease
        }

        deinit { onRelease() }
    }

    @Test("the dial it was held for is given it, and so is the side that asks without one")
    func theDialItIsHeldForIsGivenIt() {
        let bound = DialBound<Player>()
        bound.hold(Player("first"), ofDial: 3)

        #expect(bound.value(forDial: 3)?.name == "first")
        #expect(bound.value?.name == "first")
    }

    @Test("a wire of an earlier or a later dial is given nothing")
    func anotherDialIsGivenNothing() {
        let bound = DialBound<Player>()
        bound.hold(Player("first"), ofDial: 3)

        #expect(bound.value(forDial: 2) == nil)
        #expect(bound.value(forDial: 4) == nil)
    }

    @Test("what a later dial holds replaces the earlier, whose wire is then given nothing")
    func aLaterHoldReplacesTheEarlier() {
        let bound = DialBound<Player>()
        bound.hold(Player("first"), ofDial: 3)
        bound.hold(Player("second"), ofDial: 4)

        #expect(bound.value(forDial: 3) == nil)
        #expect(bound.value(forDial: 4)?.name == "second")
    }

    @Test("nothing is held before a hold, after a release, or after holding nothing")
    func nothingIsHeldWithoutAValue() {
        let bound = DialBound<Player>()
        #expect(bound.value == nil)

        bound.hold(Player("first"), ofDial: 3)
        bound.release()
        #expect(bound.value(forDial: 3) == nil)
        #expect(bound.value == nil)

        bound.hold(Player("second"), ofDial: 3)
        bound.hold(nil, ofDial: 3)
        #expect(bound.value(forDial: 3) == nil)
    }

    @Test("what is let go may ask what is held as it goes, so it is not let go under the lock")
    func theReleasedValueMayAskAsItGoes() {
        let bound = DialBound<Player>()
        let seen = Seen()
        bound.hold(Player("first") { seen.note(bound.value?.name) }, ofDial: 3)

        bound.hold(Player("second"), ofDial: 4)

        #expect(seen.names == ["second"])
    }

    private final class Seen: @unchecked Sendable {
        /// Guards `held`.
        private let lock = NSLock()
        private var held: [String?] = []

        func note(_ name: String?) { lock.withLock { held.append(name) } }
        var names: [String?] { lock.withLock { held } }
    }
}
