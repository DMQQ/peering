import Foundation
import Testing
@testable import PeeringKit

@Suite struct PadSwellTests {
    private static let shown = Date(timeIntervalSinceReferenceDate: 1_000)

    private static func after(_ seconds: TimeInterval) -> Date { shown.addingTimeInterval(seconds) }

    @Test func aPadJustShownSwellsAndIsNotAtRest() {
        let swell = PadSwell(shownAt: Self.shown)
        #expect(!swell.isAtRest)
        #expect(swell.strength(at: Self.after(PadSwell.rise)) == 1)
    }

    @Test func theSwellRisesFromNothing() {
        let swell = PadSwell(shownAt: Self.shown)
        #expect(swell.strength(at: Self.shown) == 0)
        let halfway = swell.strength(at: Self.after(PadSwell.rise / 2))
        #expect(halfway > 0)
        #expect(halfway < 1)
    }

    @Test func anUntouchedPadFadesAfterLingeringAndComesToRest() {
        var swell = PadSwell(shownAt: Self.shown)
        #expect(swell.strength(at: Self.after(PadSwell.linger)) == 1)
        let fading = swell.strength(at: Self.after(PadSwell.linger + PadSwell.settle / 2))
        #expect(fading > 0)
        #expect(fading < 1)
        let due = Self.after(PadSwell.linger + PadSwell.settle)
        #expect(swell.restsAt == due)
        #expect(swell.strength(at: due) == 0)
        swell.settle(at: due)
        #expect(swell.isAtRest)
    }

    @Test func aPadIsNotPutToRestEarly() {
        var swell = PadSwell(shownAt: Self.shown)
        swell.settle(at: Self.after(PadSwell.linger))
        #expect(!swell.isAtRest)
    }

    @Test func aHeldFingerKeepsTheSwellFullAndNeverRests() {
        var swell = PadSwell(shownAt: Self.shown)
        swell.touched(true, at: Self.after(1))
        #expect(swell.restsAt == nil)
        #expect(swell.strength(at: Self.after(60)) == 1)
        swell.settle(at: Self.after(60))
        #expect(!swell.isAtRest)
    }

    @Test func liftingTheFingerStartsTheLingerFromThatMoment() {
        var swell = PadSwell(shownAt: Self.shown)
        swell.touched(true, at: Self.after(1))
        swell.touched(false, at: Self.after(10))
        #expect(swell.restsAt == Self.after(10 + PadSwell.linger + PadSwell.settle))
        #expect(swell.strength(at: Self.after(10 + PadSwell.linger)) == 1)
    }

    @Test func aTouchWakesAPadAtRestAndTheSwellRisesAgain() {
        var swell = PadSwell(shownAt: Self.shown)
        swell.settle(at: Self.after(30))
        #expect(swell.isAtRest)
        #expect(swell.strength(at: Self.after(31)) == 0)
        swell.touched(true, at: Self.after(40))
        #expect(!swell.isAtRest)
        #expect(swell.strength(at: Self.after(40)) == 0)
        #expect(swell.strength(at: Self.after(40 + PadSwell.rise)) == 1)
    }

    @Test func aPressWithNoFingerHeldWakesThePadAndLetsItRestAgain() {
        var swell = PadSwell(shownAt: Self.shown)
        swell.settle(at: Self.after(30))
        swell.pressed(at: Self.after(40))
        #expect(!swell.isAtRest)
        #expect(swell.restsAt == Self.after(40 + PadSwell.linger + PadSwell.settle))
    }

    @Test func aPressWhileAFingerIsHeldDoesNotStartTheLinger() {
        var swell = PadSwell(shownAt: Self.shown)
        swell.touched(true, at: Self.after(1))
        swell.pressed(at: Self.after(2))
        #expect(swell.restsAt == nil)
    }
}
