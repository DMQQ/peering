import Foundation
import Testing

@testable import PeeringKit

@Suite("The Mac app reminds its owner of a waiting update")
struct UpdateReminderTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func aVersionNeverRemindedOfIsDue() {
        #expect(UpdateReminder.isDue(version: "202612190", last: nil, now: now))
    }

    @Test func theSameVersionIsNotRepeatedTheSameDay() {
        let last = UpdateReminder.Reminded(version: "202612190", at: now.addingTimeInterval(-3600))
        #expect(!UpdateReminder.isDue(version: "202612190", last: last, now: now))
    }

    @Test func aNewerVersionIsDueAtOnce() {
        let last = UpdateReminder.Reminded(version: "202612190", at: now.addingTimeInterval(-60))
        #expect(UpdateReminder.isDue(version: "202612200", last: last, now: now))
    }

    @Test func anIgnoredVersionIsRepeatedAfterThreeDays() {
        let last = UpdateReminder.Reminded(version: "202612190", at: now.addingTimeInterval(-UpdateReminder.repeatInterval))
        #expect(UpdateReminder.isDue(version: "202612190", last: last, now: now))
    }
}
