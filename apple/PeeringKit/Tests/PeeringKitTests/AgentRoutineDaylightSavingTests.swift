import Foundation
import PeeringKit
import RemoteCore
import Testing

/// New York, 2026: 02:00 to 03:00 does not exist on 8 March, and 01:00 to 02:00 happens twice on 1 November.
@Suite("A daily routine on the days the clock changes")
struct AgentRoutineDaylightSavingTests {
    private let everyDay = Array(1...7)

    private func calendar() throws -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/New_York"))
        return calendar
    }

    private func utc(_ texts: String...) throws -> [Date] {
        try texts.map { try Date($0, strategy: .iso8601) }
    }

    private func fires(_ count: Int, hour: Int, minute: Int, after start: String) throws -> [Date] {
        let calendar = try calendar()
        var last = try Date(start, strategy: .iso8601)
        return try (0..<count).map { _ in
            last = try #require(AgentRoutinePlan.nextFire(of: .daily(hour: hour, minute: minute, weekdays: everyDay), after: last, calendar: calendar))
            return last
        }
    }

    @Test("a time the day does not have runs once that day, when the clock has jumped past it")
    func aTimeThatDoesNotExist() throws {
        let found = try fires(3, hour: 2, minute: 30, after: "2026-03-07T06:00:00Z")
        let expected = try utc("2026-03-07T07:30:00Z", "2026-03-09T06:30:00Z")
        #expect([found[0], found[2]] == expected)
        // 07:00Z is 03:00 in New York, the first moment after the gap; 08:00Z would be an hour late.
        let hourAfterTheGap = try utc("2026-03-08T07:00:00Z", "2026-03-08T07:59:59Z")
        #expect((hourAfterTheGap[0]...hourAfterTheGap[1]).contains(found[1]))
    }

    @Test("a time the day has twice runs once, the first time")
    func aTimeThatHappensTwice() throws {
        let found = try fires(3, hour: 1, minute: 30, after: "2026-10-31T04:00:00Z")
        let expected = try utc("2026-10-31T05:30:00Z", "2026-11-01T05:30:00Z", "2026-11-02T06:30:00Z")
        #expect(found == expected)
    }

    @Test("a morning routine stays at nine by the clock on the wall across both changes", arguments: [
        ("2026-03-07T12:00:00Z", "2026-03-07T14:00:00Z", "2026-03-08T13:00:00Z"),
        ("2026-10-31T12:00:00Z", "2026-10-31T13:00:00Z", "2026-11-01T14:00:00Z"),
    ])
    func anOrdinaryTime(start: String, first: String, second: String) throws {
        let found = try fires(2, hour: 9, minute: 0, after: start)
        let expected = try utc(first, second)
        #expect(found == expected)
    }
}
