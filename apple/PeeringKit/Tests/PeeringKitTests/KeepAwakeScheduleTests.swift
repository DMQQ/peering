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
        #expect(daytime.isInForce(hour: 3, clientConnected: true, releasedByHand: false, powerAllowsHolding: true))
        #expect(!daytime.isInForce(hour: 3, clientConnected: false, releasedByHand: false, powerAllowsHolding: true))
    }

    @Test func onBatteryWithHoldingNotAllowedEvenAConnectedPhoneDoesNotHoldIt() {
        #expect(!daytime.isInForce(hour: 12, clientConnected: true, releasedByHand: false, powerAllowsHolding: false))
    }

    @Test func releasingByHandWinsOverEverything() {
        let off = KeepAwakeSchedule(isEnabled: false, startHour: 7, endHour: 23)
        #expect(!off.isInForce(hour: 12, clientConnected: true, releasedByHand: true, powerAllowsHolding: true))
    }

    @Test func withTheScheduleOffTheMacIsHeldAtAnyHour() {
        let off = KeepAwakeSchedule(isEnabled: false, startHour: 7, endHour: 23)
        #expect(off.isInForce(hour: 3, clientConnected: false, releasedByHand: false, powerAllowsHolding: true))
    }
}
