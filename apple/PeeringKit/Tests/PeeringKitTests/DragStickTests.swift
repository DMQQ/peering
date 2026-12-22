import CoreGraphics
import PeeringKit
import Testing

struct DragStickTests {
    private let origin = CGPoint(x: 100, y: 100)

    @Test func theKnobFollowsTheFingerInsideTheRim() {
        let stick = DragStick(origin: origin, finger: CGPoint(x: 110, y: 90), travel: 40)
        #expect(stick.knob == CGSize(width: 10, height: -10))
        #expect(stick.isHeld)
    }

    @Test func theKnobStopsAtTheRimInTheFingersDirection() {
        let stick = DragStick(origin: origin, finger: CGPoint(x: 400, y: 500), travel: 50)
        #expect(stick.knob == CGSize(width: 30, height: 40))
    }

    @Test func aLiftedFingerLeavesTheKnobCentred() {
        let stick = DragStick(origin: origin, finger: nil, travel: 40)
        #expect(stick.knob == CGSize.zero)
        #expect(!stick.isHeld)
    }
}
