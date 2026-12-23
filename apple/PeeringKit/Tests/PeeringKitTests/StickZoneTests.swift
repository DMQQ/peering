import CoreGraphics
import Testing

@testable import PeeringKit

@Suite("Where the floating joystick may appear")
struct StickZoneTests {
    private let canvas = CGSize(width: 800, height: 400)

    @Test("a drag from either lower corner brings it up", arguments: [CGPoint(x: 100, y: 300), CGPoint(x: 700, y: 300)])
    func corners(point: CGPoint) {
        #expect(StickZone.allows(point, canvas: canvas))
    }

    @Test("the middle and the top of the screen never do", arguments: [CGPoint(x: 400, y: 300), CGPoint(x: 100, y: 80), CGPoint(x: 700, y: 80)])
    func elsewhere(point: CGPoint) {
        #expect(!StickZone.allows(point, canvas: canvas))
    }

    @Test("the click buttons sit across from the stick and stay on screen")
    func clickButtons() {
        let size = CGSize(width: 132, height: 106)
        #expect(StickZone.clickButtons(for: CGPoint(x: 700, y: 300), canvas: canvas, size: size) == CGPoint(x: 100, y: 300))
        #expect(StickZone.clickButtons(for: CGPoint(x: 10, y: 390), canvas: canvas, size: size) == CGPoint(x: 734, y: 347))
    }

    @Test("only a tap on the stick itself is a tap on it")
    func tapOnStick() {
        let origin = CGPoint(x: 700, y: 300)
        #expect(StickZone.hits(CGPoint(x: 730, y: 320), stickAt: origin, diameter: 104))
        #expect(!StickZone.hits(CGPoint(x: 640, y: 300), stickAt: origin, diameter: 104))
    }
}
