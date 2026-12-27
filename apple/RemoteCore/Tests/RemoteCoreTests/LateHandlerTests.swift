import Foundation
import Testing

@testable import RemoteCore

/// What a handler was called with, in order.
private final class Heard: @unchecked Sendable {
    /// Guards `_all`.
    private let lock = NSLock()
    private var _all: [Int] = []
    var all: [Int] { lock.withLock { _all } }
    func add(_ number: Int) { lock.withLock { _all.append(number) } }
}

@Suite("A callback set after its queue began reporting")
struct LateHandlerTests {
    private typealias Handler = @Sendable (Int) -> Void

    private let queue = DispatchQueue(label: "test.late-handler")
    private let heard = Heard()

    @Test func aHandlerGivenAtTheStartHearsEachReportAsItIsMade() {
        let late = LateHandler<Handler>(queue: queue, handler: { [heard] in heard.add($0) })

        queue.sync {
            late.report { $0(7) }
            #expect(heard.all == [7])
        }
    }

    @Test func whatWasReportedBeforeAHandlerIsHandedOverInOrder() {
        let late = LateHandler<Handler>(queue: queue)
        queue.sync { for number in 1...3 { late.report { $0(number) } } }
        #expect(heard.all.isEmpty)

        late.set { [heard] in heard.add($0) }
        queue.sync {}

        #expect(heard.all == [1, 2, 3])
    }

    @Test func aReportMadeBetweenTheHandlerBeingSetAndTheHandOverKeepsItsPlace() {
        let late = LateHandler<Handler>(queue: queue)
        queue.sync {
            late.report { $0(1) }
            late.set { [heard] in heard.add($0) }
            late.report { $0(2) }
            #expect(heard.all.isEmpty, "the later report overtook the one still held")
        }
        queue.sync {}

        #expect(heard.all == [1, 2])
    }

    @Test func noMoreThanTheLimitIsHeld() {
        let late = LateHandler<Handler>(queue: queue)
        let limit = LateHandler<Handler>.limit
        queue.sync { for number in 0..<(limit + 10) { late.report { $0(number) } } }

        late.set { [heard] in heard.add($0) }
        queue.sync {}

        #expect(heard.all == Array(0..<limit))
    }

    @Test func aHandlerTakenAwayLeavesReportsForTheNextOne() {
        let late = LateHandler<Handler>(queue: queue, handler: { _ in })
        late.set(nil)
        queue.sync { late.report { $0(5) } }

        late.set { [heard] in heard.add($0) }
        queue.sync {}

        #expect(heard.all == [5])
    }
}
