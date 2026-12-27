import Foundation
import Testing

@testable import PeeringKit

struct StreamPreferenceOwnershipTests {
    private struct Format: Sendable, Equatable {
        var size: String
        var rate: Int
    }

    private typealias Ownership = StreamPreferenceOwnership<Format>

    private static let defaults = Format(size: "full", rate: 60)
    private static let phone = Data([1])
    private static let tablet = Data([2])

    private static func owned(by key: Data, of server: UInt64 = 1, choosing format: Format) -> Ownership {
        var ownership = Ownership(defaults: defaults)
        _ = ownership.phone(key, of: server, chose: format)
        return ownership
    }

    @Test func theDefaultsAreInForceUntilAPhoneChooses() {
        let ownership = Ownership(defaults: Self.defaults)
        #expect(ownership.format == Self.defaults)
        #expect(ownership.owner == nil)
    }

    @Test func aPhoneThatChoosesOwnsTheChoiceAndItIsInForce() {
        var ownership = Ownership(defaults: Self.defaults)
        let half = Format(size: "half", rate: 30)
        #expect(ownership.phone(Self.phone, of: 1, chose: half) == true)
        #expect(ownership.format == half)
        #expect(ownership.owner == Ownership.Owner(key: Self.phone, server: 1))
    }

    @Test func choosingWhatIsAlreadyInForceTakesOwnershipAndChangesNoFormat() {
        var ownership = Ownership(defaults: Self.defaults)
        #expect(ownership.phone(Self.phone, of: 1, chose: Self.defaults) == false)
        #expect(ownership.owner == Ownership.Owner(key: Self.phone, server: 1))
    }

    @Test func theOwnerLeavingGivesTheDefaultsBack() {
        var ownership = Self.owned(by: Self.phone, choosing: Format(size: "half", rate: 30))
        #expect(ownership.phoneLeft(Self.phone, of: 1) == true)
        #expect(ownership.format == Self.defaults)
        #expect(ownership.owner == nil)
    }

    @Test func aPhoneThatOwnsNothingLeavingGivesNothingBack() {
        let half = Format(size: "half", rate: 30)
        var ownership = Self.owned(by: Self.phone, choosing: half)
        #expect(ownership.phoneLeft(Self.tablet, of: 1) == false)
        #expect(ownership.format == half)
        #expect(ownership.owner == Ownership.Owner(key: Self.phone, server: 1))
    }

    @Test func aSecondPhoneThatChoosesTakesOverAndTheFirstLeavingGivesNothingBack() {
        var ownership = Self.owned(by: Self.phone, choosing: Format(size: "half", rate: 30))
        let thirty = Format(size: "full", rate: 30)
        #expect(ownership.phone(Self.tablet, of: 1, chose: thirty) == true)
        #expect(ownership.phoneLeft(Self.phone, of: 1) == false)
        #expect(ownership.format == thirty)
        #expect(ownership.phoneLeft(Self.tablet, of: 1) == true)
        #expect(ownership.format == Self.defaults)
    }

    @Test func leavingWithNobodyOwningGivesNothingBack() {
        var ownership = Ownership(defaults: Self.defaults)
        #expect(ownership.phoneLeft(Self.phone, of: 1) == false)
        #expect(ownership.phoneLeft(nil, of: 1) == false)
    }

    @Test func aChoiceFromAPhoneWithNoKeyIsInForceAndOwnedByNobody() {
        var ownership = Self.owned(by: Self.phone, choosing: Format(size: "half", rate: 30))
        let thirty = Format(size: "full", rate: 30)
        #expect(ownership.phone(nil, of: 1, chose: thirty) == true)
        #expect(ownership.owner == nil)
        #expect(ownership.phoneLeft(nil, of: 1) == false)
        #expect(ownership.format == thirty)
    }

    // MARK: - A server that stops

    @Test func aStopGivesTheOwnersChoiceBackAtOnce() {
        var ownership = Self.owned(by: Self.phone, choosing: Format(size: "half", rate: 30))
        #expect(ownership.serverStopped() == true)
        #expect(ownership.format == Self.defaults)
        #expect(ownership.owner == nil)
    }

    @Test func aStopWithNobodyOwningGivesNothingBack() {
        var ownership = Ownership(defaults: Self.defaults)
        #expect(ownership.serverStopped() == false)
    }

    @Test func theStoppedServersLateGoodbyeGivesNothingBackASecondTime() {
        var ownership = Self.owned(by: Self.phone, of: 1, choosing: Format(size: "half", rate: 30))
        _ = ownership.serverStopped()
        #expect(ownership.phoneLeft(Self.phone, of: 1) == false)
    }

    @Test func theStoppedServersLateGoodbyeDoesNotResetWhatTheSamePhoneChoseUnderTheNextServer() {
        var ownership = Self.owned(by: Self.phone, of: 1, choosing: Format(size: "half", rate: 30))
        _ = ownership.serverStopped()
        let thirty = Format(size: "full", rate: 30)
        _ = ownership.phone(Self.phone, of: 2, chose: thirty)
        #expect(ownership.phoneLeft(Self.phone, of: 1) == false)
        #expect(ownership.format == thirty)
        #expect(ownership.owner == Ownership.Owner(key: Self.phone, server: 2))
        #expect(ownership.phoneLeft(Self.phone, of: 2) == true)
        #expect(ownership.format == Self.defaults)
    }
}
