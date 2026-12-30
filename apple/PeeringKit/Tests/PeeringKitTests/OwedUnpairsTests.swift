import Foundation
import Testing

@testable import PeeringKit

@Suite struct OwedUnpairsTests {
    private let owed = OwedUnpairs(keys: ["mac-a": Data([1]), "mac-b": Data([2])])
    private let now = Date(timeIntervalSince1970: 1_000_000)

    @Test func onlyAForgottenMacOnThisNetworkIsDialled() {
        #expect(owed.due(nearby: ["mac-b", "never-paired"], underWay: [], lastAttempts: [:], now: now) == ["mac-b"])
    }

    @Test func aMacBeingToldIsNotDialledTwice() {
        #expect(owed.due(nearby: ["mac-a", "mac-b"], underWay: ["mac-a"], lastAttempts: [:], now: now) == ["mac-b"])
    }

    @Test func aMacJustTriedWaitsAMinute() {
        let tried = ["mac-a": now.addingTimeInterval(-59), "mac-b": now.addingTimeInterval(-60)]
        #expect(owed.due(nearby: ["mac-a", "mac-b"], underWay: [], lastAttempts: tried, now: now) == ["mac-b"])
    }

    @Test func aDebtSurvivesARelaunchAndOneCanBePaidAlone() {
        let temporary = TemporaryDefaults()
        let defaults = temporary.make()
        var debt = owed
        debt.clear("mac-a")
        debt.save(to: defaults)
        #expect(OwedUnpairs.load(from: defaults).keys == ["mac-b": Data([2])])
    }
}
