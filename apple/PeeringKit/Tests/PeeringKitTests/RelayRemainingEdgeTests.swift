import Foundation
import Testing

@testable import PeeringKit

struct RelayRemainingEdgeTests {
    private let noon = Date(timeIntervalSince1970: 20_000 * 86_400 + 12 * 3_600)

    private func remaining(report: RelayRemainingReport?, segments: [DateInterval], now: Date) -> TimeInterval? {
        RelayAllowance.secondsRemaining(
            allowance: 1_800, report: report, records: [],
            windowStart: RelayAllowance.windowStart(windowNumber: RelayAllowance.windowNumber(at: now)),
            liveRelaySegments: segments, now: now
        )
    }

    @Test func aReportReadAtThisVeryMomentIsShownAsItWas() {
        let report = RelayRemainingReport(seconds: 900, receivedAt: noon)
        #expect(remaining(report: report, segments: [DateInterval(start: noon.addingTimeInterval(-60), duration: 60)], now: noon) == 900)
    }

    @Test func aClockThatRanBackwardsNeverRaisesTheReport() {
        let report = RelayRemainingReport(seconds: 900, receivedAt: noon)
        #expect(remaining(report: report, segments: [], now: noon.addingTimeInterval(-10)) == 900)
    }

    @Test func relayTimeBeforeTheReportIsNotTakenOffAgain() {
        let report = RelayRemainingReport(seconds: 900, receivedAt: noon)
        let before = DateInterval(start: noon.addingTimeInterval(-600), duration: 300)
        #expect(remaining(report: report, segments: [before], now: noon.addingTimeInterval(120)) == 900)
    }

    @Test func onlyTheShareOfASegmentAfterTheReportIsTakenOff() {
        let report = RelayRemainingReport(seconds: 900, receivedAt: noon)
        let straddling = DateInterval(start: noon.addingTimeInterval(-100), duration: 160)
        #expect(remaining(report: report, segments: [straddling], now: noon.addingTimeInterval(120)) == 840)
    }

    @Test func aReportOfNothingLeftStaysAtNothing() {
        let report = RelayRemainingReport(seconds: 0, receivedAt: noon)
        let live = DateInterval(start: noon, duration: 60)
        #expect(remaining(report: report, segments: [live], now: noon.addingTimeInterval(60)) == 0)
    }

    @Test func spendingMoreThanTheReportLeavesZeroNotANegative() {
        let report = RelayRemainingReport(seconds: 30, receivedAt: noon)
        let live = DateInterval(start: noon, duration: 300)
        #expect(remaining(report: report, segments: [live], now: noon.addingTimeInterval(300)) == 0)
    }

    @Test func aReportFromYesterdayFallsBackToThePhonesOwnSum() {
        let yesterday = RelayRemainingReport(seconds: 10, receivedAt: noon.addingTimeInterval(-86_400))
        #expect(remaining(report: yesterday, segments: [], now: noon) == 1_800)
    }

    @Test func anUnmeteredPlanHasNothingRemaining() {
        let figure = RelayAllowance.secondsRemaining(
            allowance: nil, report: nil, records: [], windowStart: noon, liveRelaySegments: [], now: noon
        )
        #expect(figure == nil)
    }

    @Test func theMacMostRecentlyConnectedToIsTheOneAskedAbout() {
        let dates = ["a": noon, "b": noon.addingTimeInterval(500), "c": noon.addingTimeInterval(100)]
        #expect(RelayRemainingAskPolicy.macToAsk(paired: ["a", "b", "c"], lastConnected: dates) == "b")
    }

    @Test func aMacNeverConnectedToLosesToOneThatWas() {
        #expect(RelayRemainingAskPolicy.macToAsk(paired: ["never", "once"], lastConnected: ["once": noon]) == "once")
    }

    @Test func noPairedMacMeansNoQuestion() {
        #expect(RelayRemainingAskPolicy.macToAsk(paired: [], lastConnected: [:]) == nil)
    }
}
