import Testing

@testable import PeeringKit

struct InputHoldQueueTests {
    private typealias Queue = InputHoldQueue<Int>

    /// What the end of a wait delivers for a hold, in order.
    private func delivered(by queue: inout Queue, for hold: Queue.Hold) -> [Int] {
        var delivered: [Int] = []
        while let next = queue.next(of: hold) { delivered.append(next) }
        return delivered
    }

    /// A hold begun with `first` that everything in `rest` then joined.
    private func holding(_ first: Int, _ rest: Int...) throws -> (queue: Queue, hold: Queue.Hold) {
        var queue = Queue()
        let begun = queue.begin(with: first)
        for command in rest {
            let joined = queue.join(command)
            #expect(joined)
        }
        return (queue, try #require(begun))
    }

    @Test func inputIsNotHeldWhenNoHoldIsInProgress() {
        var queue = Queue()
        let joined = queue.join(1)
        #expect(!joined)
        #expect(!queue.isHolding)
    }

    @Test func aHoldDeliversWhatItHeldInTheOrderItCame() throws {
        var (queue, hold) = try holding(1, 2, 3)
        #expect(queue.isHolding)
        let out = delivered(by: &queue, for: hold)
        #expect(out == [1, 2, 3])
    }

    @Test func aHoldEndsOnceEverythingWasDelivered() throws {
        var (queue, hold) = try holding(1)
        _ = delivered(by: &queue, for: hold)
        #expect(!queue.isHolding)
        let joined = queue.join(2)
        #expect(!joined)
    }

    @Test func inputArrivingWhileAHoldIsBeingDeliveredKeepsItsPlaceBehindIt() throws {
        var (queue, hold) = try holding(1, 2)
        let first = queue.next(of: hold)
        let joined = queue.join(3)
        let rest = delivered(by: &queue, for: hold)
        #expect(first == 1)
        #expect(joined)
        #expect(rest == [2, 3])
    }

    @Test func aSecondHoldJoinsTheFirstInsteadOfReplacingIt() throws {
        var (queue, hold) = try holding(1)
        let second = queue.begin(with: 2)
        let out = delivered(by: &queue, for: hold)
        #expect(second == nil)
        #expect(out == [1, 2])
    }

    @Test func aResetDropsAHoldInProgress() throws {
        var (queue, hold) = try holding(1, 2)
        queue.reset()
        #expect(!queue.isHolding)
        let out = delivered(by: &queue, for: hold)
        #expect(out.isEmpty)
    }

    @Test func inputAfterAResetIsNotHeldBehindTheStaleHold() throws {
        var (queue, _) = try holding(1)
        queue.reset()
        let joined = queue.join(2)
        #expect(!joined)
    }

    @Test func aWaitThatEndsAfterAResetDeliversNothingOfTheHoldThatFollowed() throws {
        var (queue, stale) = try holding(1)
        queue.reset()
        let begun = queue.begin(with: 2)
        let current = try #require(begun)
        let joined = queue.join(3)
        #expect(joined)

        let staleOut = delivered(by: &queue, for: stale)
        #expect(staleOut.isEmpty)
        #expect(queue.isHolding)
        let currentOut = delivered(by: &queue, for: current)
        #expect(currentOut == [2, 3])
    }

    @Test func takingBackRemovesOnlyWhatMatched() throws {
        var (queue, hold) = try holding(1, 2, 3)
        queue.removeAll(of: hold) { $0.isMultiple(of: 2) }
        let out = delivered(by: &queue, for: hold)
        #expect(out == [1, 3])
    }

    @Test func takingBackForAHoldFromBeforeAResetLeavesTheNextHoldAlone() throws {
        var (queue, stale) = try holding(1)
        queue.reset()
        let begun = queue.begin(with: 2)
        let current = try #require(begun)
        queue.removeAll(of: stale) { _ in true }
        let out = delivered(by: &queue, for: current)
        #expect(out == [2])
    }

    @Test func aHoldEmptiedBeforeItsWaitEndsDeliversNothingAndEnds() throws {
        var (queue, hold) = try holding(1)
        queue.removeAll(of: hold) { _ in true }
        let out = delivered(by: &queue, for: hold)
        #expect(out.isEmpty)
        #expect(!queue.isHolding)
    }
}
