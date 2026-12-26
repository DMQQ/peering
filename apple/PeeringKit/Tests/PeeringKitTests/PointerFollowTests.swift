import CoreGraphics
import RemoteCore
import Testing

@testable import PeeringKit

struct PointerFollowTests {
    private let canvas = CGSize(width: 400, height: 800)
    private let pixels = CGSize(width: 1600, height: 1000)
    private let visible = CGRect(x: 0, y: 0, width: 400, height: 800)

    private func travel(_ x: Double, _ y: Double, zoom: CGFloat, pan: CGSize = .zero, visible: CGRect? = nil) -> CGSize {
        PointerFollow(canvas: canvas, pixelSize: pixels, baseScale: 1, visible: visible ?? self.visible)
            .travel(showing: NormalizedPoint(x: x, y: y), at: PictureViewport(zoom: zoom, pan: pan))
    }

    private func drawnX(_ x: Double, zoom: CGFloat, pan: CGFloat) -> CGFloat {
        CanvasGeometry.point(normalized: NormalizedPoint(x: x, y: 0.5), bounds: canvas, pixelSize: pixels, zoom: zoom, pan: CGSize(width: pan, height: 0))!.x
    }

    @Test("a fitted picture never moves")
    func fittedStays() {
        #expect(travel(0.99, 0.99, zoom: 1) == .zero)
    }

    @Test("the picture stays still while the pointer is away from the edges")
    func middleStays() {
        #expect(travel(0.55, 0.5, zoom: 3) == .zero)
    }

    @Test("a pointer nearing an edge is brought back to the margin")
    func nearTheEdge() {
        let moved = travel(0.66, 0.5, zoom: 3)
        #expect(moved.width < 0)
        #expect(abs(drawnX(0.66, zoom: 3, pan: moved.width) - 340) < 0.01)
        #expect(moved.height == 0)
    }

    @Test("the picture's own edge is never pulled inside the screen")
    func stopsAtThePictureEdge() {
        // Three times 400 wide leaves 400 hidden on each side.
        #expect(travel(1, 0.5, zoom: 3).width == -400)
        #expect(travel(0, 0.5, zoom: 3).width == 400)
    }

    @Test("a picture the user panned past its edge is not pushed back the other way")
    func neverPushesAway() {
        #expect(travel(1, 0.5, zoom: 3, pan: CGSize(width: -460, height: 0)).width == 0)
    }

    @Test("what covers the bottom of the screen counts as an edge")
    func coveredBottom() {
        // 250 tall at three times is 750: shorter than the screen, taller than what a panel leaves.
        let moved = travel(0.5, 1, zoom: 3, visible: CGRect(x: 0, y: 0, width: 400, height: 500))
        #expect(moved.height == -275)
    }
}
