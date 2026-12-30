import Foundation
import Testing
@testable import PeeringKit

struct ReviewPromptPolicyTests {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)
    private let day: TimeInterval = 86_400

    private func tally(sessions: Int, askedAt: Date? = nil) -> ReviewPromptPolicy.Tally {
        var tally = ReviewPromptPolicy.Tally()
        tally.qualifyingSessions = sessions
        tally.lastAskedAt = askedAt
        return tally
    }

    private func isDue(_ tally: ReviewPromptPolicy.Tally, paywall: Bool = false, pending: Bool = false, after days: Double) -> Bool {
        ReviewPromptPolicy.isDue(tally, hasPaywallOpen: paywall, hasPendingOffer: pending, now: start.addingTimeInterval(days * day))
    }

    @Test func shortSessionsDoNotCount() {
        var tally = ReviewPromptPolicy.Tally()
        tally.record(sessionDuration: 119)
        #expect(tally.qualifyingSessions == 0)
    }

    @Test func everyLongSessionCounts() {
        var tally = ReviewPromptPolicy.Tally()
        tally.record(sessionDuration: 120)
        tally.record(sessionDuration: 600)
        #expect(tally.qualifyingSessions == 2)
    }

    @Test func dueAsSoonAsTheSecondRealSessionEnds() {
        #expect(isDue(tally(sessions: 2), after: 0))
    }

    @Test func notDueAfterOnlyOneSession() {
        #expect(!isDue(tally(sessions: 1), after: 30))
    }

    @Test func notDueAgainInsideTheCooldown() {
        #expect(!isDue(tally(sessions: 9, askedAt: start.addingTimeInterval(10 * day)), after: 129.99))
    }

    @Test func dueAgainAfterTheCooldown() {
        #expect(isDue(tally(sessions: 9, askedAt: start.addingTimeInterval(10 * day)), after: 130))
    }

    @Test func neverOverAPaywallOrAPendingOffer() {
        let ready = tally(sessions: 5)
        #expect(!isDue(ready, paywall: true, after: 30))
        #expect(!isDue(ready, pending: true, after: 30))
    }
}
