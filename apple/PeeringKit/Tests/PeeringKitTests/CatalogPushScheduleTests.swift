import Foundation
import Testing

@testable import PeeringKit

@Suite("The source list is pushed at most once an interval, and at once for a change this Mac made")
struct CatalogPushScheduleTests {
    private let start = Date(timeIntervalSinceReferenceDate: 1_000)

    private func schedule() -> CatalogPushSchedule {
        CatalogPushSchedule(interval: 3)
    }

    /// The push an ask returned. The ask is made outside the macro, which cannot take a mutating call as its whole expression.
    private func asked(_ schedule: inout CatalogPushSchedule, immediate: Bool, at now: Date) throws -> CatalogPushSchedule.Push {
        let push = schedule.ask(immediate: immediate, now: now)
        return try #require(push)
    }

    @Test func theFirstAskIsPushedWithoutWaiting() {
        var schedule = schedule()

        #expect(schedule.ask(immediate: false, now: start)?.wait == 0)
    }

    @Test func anAskSoonAfterAPushWaitsOutTheRestOfTheInterval() throws {
        var schedule = schedule()
        let first = try asked(&schedule, immediate: false, at: start)
        #expect(schedule.begin(first.id, now: start) == true)

        let second = schedule.ask(immediate: false, now: start.addingTimeInterval(1))

        #expect(second?.wait == 2)
    }

    @Test func anAskAfterTheIntervalHasPassedDoesNotWait() throws {
        var schedule = schedule()
        let first = try asked(&schedule, immediate: false, at: start)
        #expect(schedule.begin(first.id, now: start) == true)

        #expect(schedule.ask(immediate: false, now: start.addingTimeInterval(5))?.wait == 0)
    }

    /// A burst of window and application changes asks many times in a moment.
    @Test func whileOnePushIsPendingAnotherAskAddsNothing() throws {
        var schedule = schedule()
        let first = try asked(&schedule, immediate: false, at: start)
        #expect(schedule.begin(first.id, now: start) == true)
        #expect(schedule.ask(immediate: false, now: start.addingTimeInterval(1)) != nil)

        #expect(schedule.ask(immediate: false, now: start.addingTimeInterval(2)) == nil)
    }

    @Test func aChangeThisMacMadeReplacesAPushThatIsStillWaiting() throws {
        var schedule = schedule()
        let first = try asked(&schedule, immediate: false, at: start)
        #expect(schedule.begin(first.id, now: start) == true)
        let waiting = try asked(&schedule, immediate: false, at: start.addingTimeInterval(1))

        let immediate = try asked(&schedule, immediate: true, at: start.addingTimeInterval(1))

        #expect(immediate.wait == 0)
        #expect(schedule.begin(waiting.id, now: start.addingTimeInterval(3)) == false)
        #expect(schedule.begin(immediate.id, now: start.addingTimeInterval(1)) == true)
    }

    @Test func aPushAboutToRunIsNotReplacedByAnImmediateOne() throws {
        var schedule = schedule()
        let aboutToRun = try asked(&schedule, immediate: false, at: start)

        #expect(schedule.ask(immediate: true, now: start) == nil)
        #expect(schedule.begin(aboutToRun.id, now: start) == true)
    }

    @Test func onceAPushHasBegunTheNextAskSchedulesANewOne() throws {
        var schedule = schedule()
        let first = try asked(&schedule, immediate: true, at: start)
        #expect(schedule.begin(first.id, now: start) == true)

        let next = try asked(&schedule, immediate: true, at: start)

        #expect(next.id != first.id)
    }
}
