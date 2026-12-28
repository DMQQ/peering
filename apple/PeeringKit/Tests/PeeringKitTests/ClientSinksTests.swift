import Testing

@testable import PeeringKit

@Suite("A client's output goes to its connection that asked last, and back to the one left when that one ends")
struct ClientSinksTests {
    private typealias Sinks = ClientSinks<Int, String>

    @Test func aClientNobodyAskedForHasNowhereToSend() {
        #expect(Sinks().sink(for: "phone") == nil)
    }

    @Test func theConnectionThatAskedLastIsWhereOutputGoes() {
        var sinks = Sinks()
        sinks.asked(1, of: "phone", sink: "old")
        sinks.asked(2, of: "phone", sink: "new")

        #expect(sinks.sink(for: "phone") == "new")
    }

    /// A phone dials again before the Mac knows its old connection is dead, and a request of the old one can still be handled after the new one's.
    @Test func whenTheOneThatAskedLastEndsOutputGoesBackToTheConnectionLeft() {
        var sinks = Sinks()
        sinks.asked(2, of: "phone", sink: "new")
        sinks.asked(1, of: "phone", sink: "old")

        sinks.connectionEnded(1, of: "phone")

        #expect(sinks.sink(for: "phone") == "new")
    }

    @Test func anOlderConnectionEndingLeavesOutputWhereItWas() {
        var sinks = Sinks()
        sinks.asked(1, of: "phone", sink: "old")
        sinks.asked(2, of: "phone", sink: "new")

        sinks.connectionEnded(1, of: "phone")

        #expect(sinks.sink(for: "phone") == "new")
    }

    @Test func aConnectionThatAsksAgainIsTheNewestOnceMore() {
        var sinks = Sinks()
        sinks.asked(1, of: "phone", sink: "first")
        sinks.asked(2, of: "phone", sink: "second")
        sinks.asked(1, of: "phone", sink: "first again")
        #expect(sinks.sink(for: "phone") == "first again")

        sinks.connectionEnded(1, of: "phone")
        #expect(sinks.sink(for: "phone") == "second")

        sinks.connectionEnded(2, of: "phone")
        #expect(sinks.sink(for: "phone") == nil)
    }

    @Test func outputDoesNotGoBackToAConnectionThatHasEnded() {
        var sinks = Sinks()
        sinks.asked(1, of: "phone", sink: "old")
        sinks.asked(2, of: "phone", sink: "new")

        sinks.connectionEnded(1, of: "phone")
        sinks.connectionEnded(2, of: "phone")

        #expect(sinks.sink(for: "phone") == nil)
    }

    @Test func aConnectionThatNeverAskedEndingChangesNothing() {
        var sinks = Sinks()
        sinks.asked(1, of: "phone", sink: "asked")

        sinks.connectionEnded(2, of: "phone")
        sinks.connectionEnded(2, of: "tablet")

        #expect(sinks.sink(for: "phone") == "asked")
        #expect(sinks.sink(for: "tablet") == nil)
    }

    @Test func oneClientsConnectionsAreNotAnothers() {
        var sinks = Sinks()
        sinks.asked(1, of: "phone", sink: "phone")
        sinks.asked(1, of: "tablet", sink: "tablet")

        sinks.connectionEnded(1, of: "phone")

        #expect(sinks.sink(for: "phone") == nil)
        #expect(sinks.sink(for: "tablet") == "tablet")
    }

    @Test func aClientThatHasGoneTakesEveryConnectionOfItsWithIt() {
        var sinks = Sinks()
        sinks.asked(1, of: "phone", sink: "old")
        sinks.asked(2, of: "phone", sink: "new")
        sinks.asked(3, of: "tablet", sink: "tablet")

        sinks.clientGone("phone")

        #expect(sinks.sink(for: "phone") == nil)
        #expect(sinks.sink(for: "tablet") == "tablet")
    }
}
