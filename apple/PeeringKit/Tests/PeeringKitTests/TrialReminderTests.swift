import Foundation
import Testing
@testable import PeeringKit

@Test("The reminder is two days before the trial ends")
func reminderComesTwoDaysBeforeTheCharge() {
    let start = Date(timeIntervalSince1970: 1_000_000)
    #expect(TrialReminder.day(trialDays: 14) == 12)
    #expect(TrialReminder.fireDate(start: start, trialDays: 14) == start.addingTimeInterval(12 * 86_400))
}

@Test("A trial too short to warn about has no reminder")
func aShortTrialHasNoReminder() {
    #expect(TrialReminder.day(trialDays: 2) == nil)
    #expect(TrialReminder.fireDate(start: .now, trialDays: 1) == nil)
}
