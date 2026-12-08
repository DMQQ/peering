import CoreGraphics
import Testing
@testable import PeeringKit

@Suite struct JoystickOrbitSweepTests {
    private let portrait: [Double] = [180, 144, 108, 72, 40]

    @Test func stillFingerOpensOnlyTheFoldedKey() {
        #expect(JoystickOrbitSweep.revealedCount(angles: portrait, radius: 87, translation: .zero) == 1)
    }

    @Test func swipingStraightUpOpensTheFirstFewKeys() {
        #expect(JoystickOrbitSweep.revealedCount(angles: portrait, radius: 87, translation: CGSize(width: 0, height: -87)) == 2)
    }

    @Test func sweepingOverTheTopOpensEveryKey() {
        #expect(JoystickOrbitSweep.revealedCount(angles: portrait, radius: 87, translation: CGSize(width: 160, height: -60)) == 5)
    }

    @Test func draggingTheOtherWayOpensNothing() {
        #expect(JoystickOrbitSweep.revealedCount(angles: portrait, radius: 87, translation: CGSize(width: 0, height: 60)) == 1)
    }

    @Test func landscapeSweepsUpFromBelowTheStick() {
        let landscape: [Double] = [196, 162, 128]
        #expect(JoystickOrbitSweep.revealedCount(angles: landscape, radius: 87, translation: CGSize(width: 30, height: -110)) == 3)
    }
}
