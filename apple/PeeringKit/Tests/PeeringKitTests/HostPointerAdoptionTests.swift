import Testing

@testable import PeeringKit

struct HostPointerAdoptionTests {
    @Test func reportIsAdoptedWhileThisDeviceHasNeverPlacedThePointer() {
        #expect(HostPointerAdoption.adopts(isTouched: false, hasPlacedPointer: false))
    }

    @Test func reportArrivingLateAfterThisDevicePlacedThePointerIsIgnored() {
        #expect(!HostPointerAdoption.adopts(isTouched: false, hasPlacedPointer: true))
    }

    @Test func reportWhileAFingerIsDownIsIgnored() {
        #expect(!HostPointerAdoption.adopts(isTouched: true, hasPlacedPointer: false))
    }
}
