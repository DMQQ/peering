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

    @Test func aMacNeverConnectedToLosesToOneThatWas() {
        #expect(RelayRemainingAskPolicy.macToAsk(paired: ["never", "once"], lastConnected: ["once": noon]) == "once")
    }
}
