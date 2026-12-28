import Foundation
import RemoteCore
import Testing

@testable import PeeringKit

@Suite("Delivering a forget the Mac never heard")
struct PushForgetPolicyTests {
    private let temporary = TemporaryDefaults()
    private let now = Date(timeIntervalSince1970: 2_000_000_000)

    private func owing(_ hostID: String = "mac") -> PushForgetDebt {
        var debt = PushForgetDebt()
        debt.owe(hostID)
        return debt
    }

    private func shouldTry(
        _ debt: PushForgetDebt? = nil,
        by kinds: Set<PathKind> = [.lan],
        lastAttempt: Date? = nil,
        sessionOpen: Bool = false
    ) -> Bool {
        PushForgetPolicy.shouldTry(
            hostID: "mac", debt: debt ?? owing(), reachableBy: kinds,
            lastAttempt: lastAttempt, now: now, realSessionOpen: sessionOpen
        )
    }

    @Test func aMacReachableOnTheLANIsTried() {
        #expect(shouldTry(by: [.lan]))
    }

    @Test func aMacReachableDirectlyIsTried() {
        #expect(shouldTry(by: [.tailnet]))
        #expect(shouldTry(by: [.relay, .lan]))
    }

    @Test func aMacOnlyTheRelayReachesIsLeftOwed() {
        #expect(!shouldTry(by: [.relay]))
        #expect(!shouldTry(by: []))
    }

    @Test func aMacTriedWithinAMinuteIsNotTriedAgain() {
        #expect(!shouldTry(lastAttempt: now.addingTimeInterval(-59)))
        #expect(shouldTry(lastAttempt: now.addingTimeInterval(-60)))
    }

    @Test func aMacWithARealSessionOpenIsNotTried() {
        #expect(!shouldTry(sessionOpen: true))
    }

    @Test func aMacThatIsNotOwedIsNotTried() {
        #expect(!shouldTry(PushForgetDebt()))
        #expect(!shouldTry(owing("another")))
    }

    @Test func aClearedDebtIsNotTried() {
        var debt = owing()
        debt.clear("mac")
        #expect(!shouldTry(debt))
    }

    @Test func theDebtSurvivesASaveAndLoad() {
        var debt = owing()
        debt.owe("second")
        let defaults = temporary.make()
        debt.save(to: defaults)
        #expect(PushForgetDebt.load(from: defaults) == debt)
    }
}
