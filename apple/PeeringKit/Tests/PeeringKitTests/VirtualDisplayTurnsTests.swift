import Testing

@testable import PeeringKit

@Suite("Displays made for phones change one at a time")
struct VirtualDisplayTurnsTests {
    @Test func aSecondRequestDuringTheFirstIsRefused() {
        var turns = VirtualDisplayTurns()
        let first = turns.beginMaking()
        #expect(first != nil)
        let second = turns.beginMaking()
        #expect(second == nil)
        let removal = turns.beginRemoving()
        #expect(!removal)
        turns.end()
        let laterRemoval = turns.beginRemoving()
        #expect(laterRemoval)
        let during = turns.beginMaking()
        #expect(during == nil)
    }

    @Test func aDisplayMadeWhileItsPhoneStayedIsWanted() throws {
        var turns = VirtualDisplayTurns()
        let makingTurn = turns.beginMaking()
        let making = try #require(makingTurn)
        #expect(turns.isWanted(making))
    }

    @Test func phonesLeavingMakeTheOneBeingMadeUnwanted() throws {
        var turns = VirtualDisplayTurns()
        let makingTurn = turns.beginMaking()
        let making = try #require(makingTurn)
        turns.phonesLeft()
        #expect(!turns.isWanted(making))
    }

    @Test func theNextPhoneWaitsForTheAbandonedOneAndThenGetsItsOwn() throws {
        var turns = VirtualDisplayTurns()
        let abandonedTurn = turns.beginMaking()
        let abandoned = try #require(abandonedTurn)
        turns.phonesLeft()
        let refused = turns.beginMaking()
        #expect(refused == nil)
        turns.end()
        let nextTurn = turns.beginMaking()
        let next = try #require(nextTurn)
        #expect(turns.isWanted(next))
        #expect(!turns.isWanted(abandoned))
    }

    @Test func aQuitRefusesEveryChangeForGood() throws {
        var turns = VirtualDisplayTurns()
        let makingTurn = turns.beginMaking()
        let making = try #require(makingTurn)
        turns.quit()
        turns.end()
        #expect(!turns.isWanted(making))
        let made = turns.beginMaking()
        #expect(made == nil)
        let removes = turns.beginRemoving()
        #expect(!removes)
        #expect(turns.isQuitting)
    }
}
