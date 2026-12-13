import Testing

@testable import PeeringKit

@Suite struct KeepAwakeScheduleTests {
    private let overnight = KeepAwakeSchedule(isEnabled: true, startHour: 22, endHour: 6)
    private let daytime = KeepAwakeSchedule(isEnabled: true, startHour: 7, endHour: 23)

    @Test func anOvernightWindowCrossesMidnight() {
        #expect(overnight.covers(hour: 23))
        #expect(overnight.covers(hour: 0))
        #expect(overnight.covers(hour: 5))
        #expect(!overnight.covers(hour: 6))
        #expect(!overnight.covers(hour: 12))
        #expect(overnight.covers(hour: 22))
    }

    @Test func aDaytimeWindowEndsBeforeItsEndHour() {
        #expect(daytime.covers(hour: 7))
        #expect(daytime.covers(hour: 22))
        #expect(!daytime.covers(hour: 23))
        #expect(!daytime.covers(hour: 6))
    }

    @Test func equalHoursMeanAllDay() {
        let allDay = KeepAwakeSchedule(isEnabled: true, startHour: 9, endHour: 9)
        #expect((0..<24).allSatisfy(allDay.covers(hour:)))
    }

    @Test func aConnectedPhoneKeepsTheMacAwakeOutsideTheHours() {
        #expect(daytime.isInForce(hour: 3, clientConnected: true, release: .notReleased, powerAllowsHolding: true))
        #expect(!daytime.isInForce(hour: 3, clientConnected: false, release: .notReleased, powerAllowsHolding: true))
    }

    @Test func onBatteryWithHoldingNotAllowedEvenAConnectedPhoneDoesNotHoldIt() {
        #expect(!daytime.isInForce(hour: 12, clientConnected: true, release: .notReleased, powerAllowsHolding: false))
    }

    @Test func releasingByHandWinsOverEverything() {
        let off = KeepAwakeSchedule(isEnabled: false, startHour: 7, endHour: 23)
        #expect(!off.isInForce(hour: 12, clientConnected: true, release: .byUser, powerAllowsHolding: true))
    }

    /// Stop went through the user's release path, so the pane told the user they had let go when they had only stopped hosting.
    @Test func stoppingHostingIsNotReportedAsTheUsersRelease() {
        let off = KeepAwakeSchedule(isEnabled: false, startHour: 7, endHour: 23)
        #expect(off.withholding(hour: 12, clientConnected: false, release: .hostStopped, powerAllowsHolding: true) == .hostStopped)
        #expect(off.withholding(hour: 12, clientConnected: false, release: .byUser, powerAllowsHolding: true) == .releasedByUser)
    }

    @Test func anyReleaseLetsGoEvenWithAPhoneConnected() {
        for release in [KeepAwakeRelease.byUser, .hostStopped] {
            #expect(!daytime.isInForce(hour: 12, clientConnected: true, release: release, powerAllowsHolding: true))
        }
    }

    @Test func batteryIsNamedBeforeARelease() {
        #expect(daytime.withholding(hour: 12, clientConnected: false, release: .byUser, powerAllowsHolding: false) == .onBattery)
    }

    @Test func outsideTheHoursSaysWhenItHoldsAgain() {
        #expect(daytime.withholding(hour: 3, clientConnected: false, release: .notReleased, powerAllowsHolding: true) == .outsideHours(resumesAtHour: daytime.startHour))
    }

    @Test func insideTheHoursNothingIsWithheld() {
        #expect(daytime.withholding(hour: 12, clientConnected: false, release: .notReleased, powerAllowsHolding: true) == nil)
    }

    @Test func aConnectedPhoneOutsideTheHoursIsNotWithheld() {
        #expect(daytime.withholding(hour: 3, clientConnected: true, release: .notReleased, powerAllowsHolding: true) == nil)
    }

    @Test func onlyNotReleasedCountsAsHolding() {
        #expect(KeepAwakeRelease.notReleased.isReleased == false)
        #expect(KeepAwakeRelease.byUser.isReleased)
        #expect(KeepAwakeRelease.hostStopped.isReleased)
    }

    @Test func withTheScheduleOffTheMacIsHeldAtAnyHour() {
        let off = KeepAwakeSchedule(isEnabled: false, startHour: 7, endHour: 23)
        #expect(off.isInForce(hour: 3, clientConnected: false, release: .notReleased, powerAllowsHolding: true))
    }
}
