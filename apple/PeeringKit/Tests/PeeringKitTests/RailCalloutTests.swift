import CoreGraphics
import Testing

@testable import PeeringKit

@Suite struct RailCalloutTests {
    @Test func aCardWithRoomIsCentredOnItsControlAndPointsStraightAtIt() {
        let callout = RailCallout(anchor: 200, height: 400, margin: 8)
        #expect(callout.top(cardHeight: 120) == 140)
        #expect(callout.tipOffset(cardHeight: 120) == 0)
    }

    @Test func aControlNearTheTopKeepsTheCardOnScreenAndTheTipOnTheControl() {
        let callout = RailCallout(anchor: 30, height: 400, margin: 8)
        #expect(callout.top(cardHeight: 120) == 8)
        // The card's middle is at 68, the control at 30.
        #expect(callout.tipOffset(cardHeight: 120) == -38)
    }

    @Test func aControlNearTheBottomKeepsTheCardOnScreenAndTheTipOnTheControl() {
        let callout = RailCallout(anchor: 380, height: 400, margin: 8)
        // 400 less the margin and the card.
        #expect(callout.top(cardHeight: 120) == 272)
        // The card's middle is at 332, the control at 380.
        #expect(callout.tipOffset(cardHeight: 120) == 48)
    }

    @Test func aCardTallerThanTheRoomStartsAtTheTopMargin() {
        let callout = RailCallout(anchor: 300, height: 400, margin: 8)
        #expect(callout.top(cardHeight: 500) == 8)
        // The card's middle is at 258, the control at 300.
        #expect(callout.tipOffset(cardHeight: 500) == 42)
    }

    @Test func aControlScrolledOutOfSightStillLeavesTheCardOnScreen() {
        #expect(RailCallout(anchor: -60, height: 400, margin: 8).top(cardHeight: 120) == 8)
        #expect(RailCallout(anchor: 900, height: 400, margin: 8).top(cardHeight: 120) == 272)
    }

    @Test func theRoomIsTheHeightLessBothMargins() {
        #expect(RailCallout(anchor: 0, height: 400, margin: 8).room == 384)
        #expect(RailCallout(anchor: 0, height: 10, margin: 8).room == 0)
    }
}
