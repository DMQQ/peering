import Foundation
import Testing
@testable import PeeringKit

struct ChosenSourceOwnershipTests {
    private let phone = Data([1, 2, 3])
    private let tablet = Data([9, 9, 9])

    /// A session that ended in the background left its choice behind, and the next attach started that source ahead of the one the reconnecting phone asked for.
    @Test func aChoiceGoesWithTheClientWhoseLastConnectionClosedWhilePaused() {
        #expect(ChosenSourceOwnership.survivesPausedDeparture(of: phone, someoneIsServed: false, stillConnected: []) == false)
    }

    @Test func aChoiceStaysWhileTheSameClientKeepsAConnectionItCanResumeOn() {
        #expect(ChosenSourceOwnership.survivesPausedDeparture(of: phone, someoneIsServed: false, stillConnected: [tablet, phone]))
    }

    @Test func anotherClientsIdleConnectionDoesNotKeepTheChoice() {
        #expect(ChosenSourceOwnership.survivesPausedDeparture(of: phone, someoneIsServed: false, stillConnected: [tablet, nil]) == false)
    }

    /// The choice is then the served client's, whoever paused and left.
    @Test func aChoiceStaysWhileSomeoneIsBeingServed() {
        #expect(ChosenSourceOwnership.survivesPausedDeparture(of: phone, someoneIsServed: true, stillConnected: []))
        #expect(ChosenSourceOwnership.survivesPausedDeparture(of: nil, someoneIsServed: true, stillConnected: []))
    }

    @Test func aConnectionThatNeverProvedAKeyKeepsNothing() {
        #expect(ChosenSourceOwnership.survivesPausedDeparture(of: nil, someoneIsServed: false, stillConnected: [nil]) == false)
    }
}
