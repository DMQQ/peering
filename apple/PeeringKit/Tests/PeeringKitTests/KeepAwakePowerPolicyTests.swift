import Testing
@testable import PeeringKit

struct KeepAwakePowerPolicyTests {
    private let charging = PowerSourceReading(supply: .adapter, batteryPercent: 40, isCharging: true)
    private let full = PowerSourceReading(supply: .adapter, batteryPercent: 100, isCharging: false)
    private let draining = PowerSourceReading(supply: .battery, batteryPercent: 60, isCharging: false)

    @Test func holdsWhileChargingWithoutAskingForBattery() {
        #expect(KeepAwakePowerPolicy.allowsHolding(charging, allowedOnBattery: false))
    }

    @Test func holdsOnTheAdapterWithAFullBattery() {
        #expect(KeepAwakePowerPolicy.allowsHolding(full, allowedOnBattery: false))
    }

    @Test func letsAMacSleepOnBatteryUnlessAskedOtherwise() {
        #expect(!KeepAwakePowerPolicy.allowsHolding(draining, allowedOnBattery: false))
    }

    @Test func holdsOnBatteryOnceAskedExplicitly() {
        #expect(KeepAwakePowerPolicy.allowsHolding(draining, allowedOnBattery: true))
    }

    @Test func aMacWithNoBatteryCountsAsPluggedIn() {
        #expect(KeepAwakePowerPolicy.allowsHolding(.mains, allowedOnBattery: false))
    }
}
