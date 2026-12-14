import Foundation
import Testing
@testable import PeeringKit

struct RelayRemainingEstimateTests {
    private static let windowStart = RelayAllowance.windowStart(windowNumber: 20_000)
    private static let allowance: TimeInterval = 1_800
    private static let now = windowStart.addingTimeInterval(7_200)

    private func record(duration: TimeInterval) -> ClientSessionRecord {
        let endedAt = Self.windowStart.addingTimeInterval(3_600)
        return ClientSessionRecord(
            id: UUID(), hostID: "A1B2C3", hostName: "Studio",
            startedAt: endedAt.addingTimeInterval(-duration), endedAt: endedAt,
            path: .relay, videoBytesReceived: 0, logs: []
        )
    }

    private func remaining(
        allowance: TimeInterval? = Self.allowance,
        report: RelayRemainingReport?,
        records: [ClientSessionRecord] = [],
        live: [DateInterval] = []
    ) -> TimeInterval? {
        RelayAllowance.secondsRemaining(
            allowance: allowance,
            report: report,
            records: records,
            windowStart: Self.windowStart,
            liveRelaySegments: live,
            now: Self.now
        )
    }

    @Test("with no report the phone's own sum answers")
    func noReportUsesLocalSum() {
        #expect(remaining(report: nil, records: [record(duration: 600)]) == 1_200)
    }

    @Test("a report from an earlier window is ignored")
    func oldWindowReportIgnored() {
        let stale = RelayRemainingReport(seconds: 50, receivedAt: Self.windowStart.addingTimeInterval(-10))
        #expect(remaining(report: stale, records: [record(duration: 600)]) == 1_200)
    }

    @Test("a zero report holds for the window, live session or not")
    func zeroHolds() {
        let zero = RelayRemainingReport(seconds: 0, receivedAt: Self.now.addingTimeInterval(-100))
        let live = DateInterval(start: Self.now.addingTimeInterval(-50), duration: 50)
        #expect(remaining(report: zero, live: [live]) == 0)
    }

    @Test("a positive report with no live session is returned as it is")
    func positiveReportAsIs() {
        let report = RelayRemainingReport(seconds: 900, receivedAt: Self.now.addingTimeInterval(-3_000))
        #expect(remaining(report: report, records: [record(duration: 600)]) == 900)
    }

    @Test("a stretch that began before the report loses only the time after it")
    func stretchBeforeReportLosesTheTailOnly() {
        let received = Self.now.addingTimeInterval(-100)
        let report = RelayRemainingReport(seconds: 900, receivedAt: received)
        let live = DateInterval(start: received.addingTimeInterval(-500), end: Self.now)
        #expect(remaining(report: report, live: [live]) == 800)
    }

    @Test("a stretch that began after the report loses its whole length")
    func stretchAfterReportLosesAll() {
        let received = Self.now.addingTimeInterval(-300)
        let report = RelayRemainingReport(seconds: 900, receivedAt: received)
        let live = DateInterval(start: received.addingTimeInterval(100), end: Self.now)
        #expect(remaining(report: report, live: [live]) == 700)
    }

    @Test("it never goes below zero")
    func neverNegative() {
        let received = Self.now.addingTimeInterval(-300)
        let report = RelayRemainingReport(seconds: 100, receivedAt: received)
        let live = DateInterval(start: received, end: Self.now)
        #expect(remaining(report: report, live: [live]) == 0)
    }

    @Test("an unmetered plan has no figure")
    func unmeteredIsNil() {
        let report = RelayRemainingReport(seconds: 900, receivedAt: Self.now)
        #expect(remaining(allowance: nil, report: report) == nil)
    }

    @Test("a report survives a Codable round trip")
    func reportRoundTrips() throws {
        let report = RelayRemainingReport(seconds: 742, receivedAt: Self.now)
        let data = try JSONEncoder().encode(report)
        #expect(try JSONDecoder().decode(RelayRemainingReport.self, from: data) == report)
    }
}

struct RelayRemainingAskPolicyTests {
    private let now = Date(timeIntervalSince1970: 1_000_000)

    private func ask(
        metered: Bool = true,
        hasIdentity: Bool = true,
        macID: String? = "A1B2C3",
        live: Bool = false,
        lastAskedAt: Date? = nil
    ) -> Bool {
        RelayRemainingAskPolicy.shouldAsk(
            isMetered: metered, hasIdentity: hasIdentity, macID: macID,
            relayedSessionLive: live, lastAskedAt: lastAskedAt, now: now
        )
    }

    @Test("it asks the first time")
    func asksFirst() { #expect(ask()) }

    @Test("it does not ask again within sixty seconds, and does after")
    func throttled() {
        #expect(!ask(lastAskedAt: now.addingTimeInterval(-59)))
        #expect(ask(lastAskedAt: now.addingTimeInterval(-60)))
    }

    @Test("it never asks while a relayed session is live")
    func notWhileLive() { #expect(!ask(live: true)) }

    @Test("it never asks on an unmetered plan, without identity or without a Mac")
    func notWithoutPrerequisites() {
        #expect(!ask(metered: false))
        #expect(!ask(hasIdentity: false))
        #expect(!ask(macID: nil))
    }

    @Test("the Mac asked about is the most recently connected paired one")
    func mostRecentMac() {
        let last = ["B": now, "A": now.addingTimeInterval(-10)]
        #expect(RelayRemainingAskPolicy.macToAsk(paired: ["A", "B", "C"], lastConnected: last) == "B")
        #expect(RelayRemainingAskPolicy.macToAsk(paired: ["C"], lastConnected: [:]) == "C")
        #expect(RelayRemainingAskPolicy.macToAsk(paired: [], lastConnected: last) == nil)
    }
}
