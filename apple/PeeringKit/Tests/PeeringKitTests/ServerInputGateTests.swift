import Testing

@testable import PeeringKit

struct ServerInputGateTests {
    private typealias Gate = ServerInputGate<Int>

    /// What the end of a wait delivers for a hold, in order.
    private func delivered(by gate: inout Gate, for hold: Gate.Hold) -> [Int] {
        var delivered: [Int] = []
        while let next = gate.next(of: hold) {
            delivered.append(next)
        }
        return delivered
    }

    // MARK: - While the server is up

    @Test func inputPassesWhenNothingIsHeld() {
        var gate = Gate()
        #expect(gate.arrive(1) == .free)
    }

    @Test func inputArrivingDuringAHoldJoinsItAndIsDeliveredInOrder() throws {
        var gate = Gate()
        let begun = gate.beginHold(with: 1)
        let hold = try #require(begun)
        #expect(gate.arrive(2) == .joinedHold)
        #expect(gate.beginHold(with: 3) == nil)
        #expect(delivered(by: &gate, for: hold) == [1, 2, 3])
        #expect(gate.arrive(4) == .free)
    }

    @Test func aClientLeavingDropsWhatWasHeldAndLeavesTheGateOpen() throws {
        var gate = Gate()
        let begun = gate.beginHold(with: 1)
        let hold = try #require(begun)
        gate.clientsLeft()
        #expect(delivered(by: &gate, for: hold).isEmpty)
        #expect(gate.arrive(2) == .free)
    }

    @Test func whatAHoldMustNotDeliverAfterAllIsTakenBack() throws {
        var gate = Gate()
        let begun = gate.beginHold(with: 1)
        let hold = try #require(begun)
        _ = gate.arrive(2)
        gate.removeAll(of: hold) { $0 == 1 }
        #expect(delivered(by: &gate, for: hold) == [2])
    }

    // MARK: - Once the server has stopped

    @Test func inputOfAStoppedServerIsRefused() {
        var gate = Gate()
        gate.serverStopped()
        #expect(gate.arrive(1) == .refused)
    }

    @Test func aStoppedServerHoldsNothingNew() {
        var gate = Gate()
        gate.serverStopped()
        #expect(gate.beginHold(with: 1) == nil)
        #expect(gate.arrive(2) == .refused)
    }

    @Test func aHoldStillWaitingWhenTheServerStopsDeliversNothing() throws {
        var gate = Gate()
        let begun = gate.beginHold(with: 1)
        let hold = try #require(begun)
        _ = gate.arrive(2)
        gate.serverStopped()
        #expect(delivered(by: &gate, for: hold).isEmpty)
    }

    @Test func aClientLeavingDoesNotOpenAStoppedGateAgain() {
        var gate = Gate()
        gate.serverStopped()
        gate.clientsLeft()
        #expect(gate.arrive(1) == .refused)
    }
}
