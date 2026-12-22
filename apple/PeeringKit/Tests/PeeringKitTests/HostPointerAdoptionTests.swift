import Testing

@testable import PeeringKit

struct HostPointerAdoptionTests {
    @Test func reportWhileFingerIsDownIsIgnoredHoweverLongSinceTheLastMove() {
        #expect(!HostPointerAdoption.adopts(isTouched: true, sinceLastMove: 10, quiet: HostPointerAdoption.joystickQuiet))
        #expect(!HostPointerAdoption.adopts(isTouched: true, sinceLastMove: nil, quiet: HostPointerAdoption.trackpadQuiet))
    }

    @Test func reportAfterReleaseAndPastTheQuietPeriodIsAdopted() {
        #expect(HostPointerAdoption.adopts(isTouched: false, sinceLastMove: 0.6, quiet: HostPointerAdoption.trackpadQuiet))
        #expect(HostPointerAdoption.adopts(isTouched: false, sinceLastMove: 0.3, quiet: HostPointerAdoption.joystickQuiet))
    }

    @Test func reportInsideTheQuietPeriodIsIgnored() {
        #expect(!HostPointerAdoption.adopts(isTouched: false, sinceLastMove: 0.1, quiet: HostPointerAdoption.joystickQuiet))
        #expect(!HostPointerAdoption.adopts(isTouched: false, sinceLastMove: 0.4, quiet: HostPointerAdoption.trackpadQuiet))
    }

    @Test func reportWhenNoMoveWasEverSentIsAdopted() {
        #expect(HostPointerAdoption.adopts(isTouched: false, sinceLastMove: nil, quiet: HostPointerAdoption.joystickQuiet))
    }

    @Test func settleReportThreeTenthsAfterTheLastMoveIsAdoptedWithFingerUp() {
        #expect(HostPointerAdoption.adopts(isTouched: false, sinceLastMove: 0.3, quiet: HostPointerAdoption.joystickQuiet))
    }

    @Test func joystickQuietPeriodIsBelowTheHostsSettleDelayOfThreeTenths() {
        #expect(HostPointerAdoption.joystickQuiet < 0.3)
    }

    @Test func reportLongAfterThePhonesLastMoveIsAHandOnTheMacAndDoesNotTakeThePointer() {
        #expect(!HostPointerAdoption.adopts(isTouched: false, sinceLastMove: 1.5, quiet: HostPointerAdoption.joystickQuiet))
        #expect(!HostPointerAdoption.adopts(isTouched: false, sinceLastMove: 60, quiet: HostPointerAdoption.trackpadQuiet))
    }
}
