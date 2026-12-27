import Foundation
import Testing

@testable import PeeringKit

struct EntitlementRelayTimeTests {
    /// Noon inside one relay window, so an hour either side stays in it.
    static let noon = RelayAllowance.windowStart(windowNumber: 20_000).addingTimeInterval(12 * 3_600)
    static let freeAllowance: TimeInterval = 30 * 60

    private func remaining(
        _ standing: Entitlement.Standing,
        report: RelayRemainingReport? = nil,
        records: [ClientSessionRecord] = [],
        live: [DateInterval] = [],
        now: Date = noon
    ) -> TimeInterval? {
        entitlement(standing).relaySecondsRemaining(report: report, records: records, liveRelaySegments: live, now: now)
    }

    private func relayed(seconds: TimeInterval, endingAt end: Date = noon) -> ClientSessionRecord {
        ClientSessionRecord(
            id: UUID(),
            hostID: nil,
            hostName: "Studio",
            startedAt: end.addingTimeInterval(-seconds),
            endedAt: end,
            path: .relay,
            videoBytesReceived: 0,
            logs: []
        )
    }

    @Test func relayTimeIsLimitedOnlyForAKnownUnpaidStanding() {
        #expect(entitlement(.mustBuy).relayLimit == .daily(seconds: Self.freeAllowance))
        #expect(entitlement(.free).relayLimit == .daily(seconds: Self.freeAllowance))
        #expect(entitlement(.paid(.relay)).relayLimit == .unlimited)
        #expect(entitlement(.paid(.pro)).relayLimit == .unlimited)
    }

    /// Not limited and not unlimited: a meter drawn while the store loads would flash at a subscriber.
    @Test func relayTimeIsNeitherLimitedNorUnlimitedWhileItIsNotKnown() {
        #expect(entitlement(.loading).relayLimit == .unknown)
        #expect(entitlement(.unconfirmed).relayLimit == .unknown)
    }

    @Test func nothingIsCountedDownWhileTheStandingIsNotKnown() {
        let report = RelayRemainingReport(seconds: 120, receivedAt: Self.noon)
        #expect(remaining(.loading, report: report) == nil)
        #expect(remaining(.unconfirmed, report: report) == nil)
    }

    /// The relay meters a receipt it does not believe (a sandbox one, a product it does not know). The purchase still stands here.
    @Test func aCountFromTheRelayIsNotHeldAgainstSomeoneWhoPaid() {
        let spent = RelayRemainingReport(seconds: 0, receivedAt: Self.noon)
        #expect(remaining(.paid(.pro), report: spent) == nil)
        #expect(entitlement(.paid(.pro)).paywall(at: .relayRefusal) == nil)
    }

    @Test func anUntouchedAllowanceIsWholeWithNoWordFromTheRelay() {
        #expect(remaining(.free) == Self.freeAllowance)
    }

    @Test func theRelaysOwnCountOutranksThisPhonesSum() {
        let report = RelayRemainingReport(seconds: 240, receivedAt: Self.noon)
        #expect(remaining(.free, report: report, records: [relayed(seconds: 60)]) == 240)
    }

    @Test func thisPhonesSumIsUsedOnceTheRelaysCountIsFromAnEarlierWindow() {
        let yesterday = RelayRemainingReport(seconds: 0, receivedAt: Self.noon.addingTimeInterval(-RelayAllowance.windowLength))
        #expect(remaining(.free, report: yesterday, records: [relayed(seconds: 600)]) == Self.freeAllowance - 600)
    }

    @Test func theLastSecondOfTheAllowanceIsStillTime() {
        #expect(remaining(.free, records: [relayed(seconds: Self.freeAllowance - 1)]) == 1)
    }

    @Test func anAllowanceSpentExactlyLeavesNothing() {
        #expect(remaining(.free, records: [relayed(seconds: Self.freeAllowance)]) == 0)
    }

    @Test func timeOverTheAllowanceIsNeverNegative() {
        #expect(remaining(.free, records: [relayed(seconds: Self.freeAllowance + 300)]) == 0)
    }

    @Test func aZeroFromTheRelayStaysZeroWhateverThisPhoneCounted() {
        let spent = RelayRemainingReport(seconds: 0, receivedAt: Self.noon.addingTimeInterval(-60))
        #expect(remaining(.free, report: spent) == 0)
    }

    @Test func aLiveRelayedSessionComesOffTheRelaysCountFromTheMomentItWasGiven() {
        let report = RelayRemainingReport(seconds: 300, receivedAt: Self.noon.addingTimeInterval(-100))
        let live = DateInterval(start: Self.noon.addingTimeInterval(-400), end: Self.noon)
        #expect(remaining(.free, report: report, live: [live]) == 200)
    }

    @Test func theAllowanceComesBackWhenTheWindowTurnsOver() {
        let lastSecondOfTheWindow = RelayAllowance.windowStart(windowNumber: 20_001).addingTimeInterval(-1)
        let spentToday = [relayed(seconds: Self.freeAllowance, endingAt: lastSecondOfTheWindow)]
        #expect(remaining(.free, records: spentToday, now: lastSecondOfTheWindow) == 0)
        #expect(remaining(.free, records: spentToday, now: lastSecondOfTheWindow.addingTimeInterval(1)) == Self.freeAllowance)
    }

    @Test func someoneWhoMustBuyIsMeteredLikeAnyoneUnpaid() {
        #expect(remaining(.mustBuy, records: [relayed(seconds: 600)]) == Self.freeAllowance - 600)
    }
}
