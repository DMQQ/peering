import CoreGraphics
import RemoteCore
import Testing

@testable import PeeringKit

/// A touch on the picture must reach the Mac at the spot drawn under the finger, at any zoom and pan.
@Suite("Where a touch on the picture lands on the Mac")
struct CanvasGeometryTests {
    /// A portrait phone canvas and a 16:10 Mac, so the picture is letterboxed top and bottom.
    private let canvas = CGSize(width: 400, height: 800)
    private let mac = CGSize(width: 2880, height: 1800)

    private func touch(_ point: CGPoint, zoom: CGFloat = 1, pan: CGSize = .zero) throws -> NormalizedPoint {
        try #require(CanvasGeometry.normalized(point: point, bounds: canvas, pixelSize: mac, zoom: zoom, pan: pan))
    }

    private func expectClose(_ actual: NormalizedPoint, _ x: Double, _ y: Double, sourceLocation: SourceLocation = #_sourceLocation) {
        #expect(abs(actual.x - x) < 1e-9 && abs(actual.y - y) < 1e-9, "got (\(actual.x), \(actual.y)), wanted (\(x), \(y))", sourceLocation: sourceLocation)
    }

    @Test("a zoom from the trackpad holds the pointer's spot still, and stays on screen when the pointer is off it")
    func zoomAnchor() {
        let pointer = NormalizedPoint(x: 0.75, y: 0.5)
        #expect(CanvasGeometry.zoomAnchor(pointer: pointer, bounds: canvas, pixelSize: mac, zoom: 1, pan: .zero) == CGPoint(x: 300, y: 400))
        #expect(CanvasGeometry.zoomAnchor(pointer: pointer, bounds: canvas, pixelSize: mac, zoom: 3, pan: CGSize(width: 400, height: 0)) == CGPoint(x: 400, y: 400))
        #expect(CanvasGeometry.zoomAnchor(pointer: pointer, bounds: .zero, pixelSize: nil, zoom: 1, pan: .zero) == .zero)
    }

    @Test("a finger's travel is the same share of the picture wherever it starts, at any zoom")
    func travel() {
        let fitted = CanvasGeometry.normalizedTravel(of: CGSize(width: 100, height: 25), bounds: canvas, pixelSize: mac, zoom: 1)
        #expect(abs(fitted.width - 0.25) < 1e-9 && abs(fitted.height - 0.1) < 1e-9)
        let zoomed = CanvasGeometry.normalizedTravel(of: CGSize(width: 100, height: 25), bounds: canvas, pixelSize: mac, zoom: 2)
        #expect(abs(zoomed.width - 0.125) < 1e-9 && abs(zoomed.height - 0.05) < 1e-9)
    }

    @Test("with no picture to measure against, a finger carries the pointer nowhere")
    func travelWithoutAPicture() {
        #expect(CanvasGeometry.normalizedTravel(of: CGSize(width: 40, height: 40), bounds: .zero, pixelSize: mac, zoom: 1) == .zero)
        #expect(CanvasGeometry.normalizedTravel(of: CGSize(width: 40, height: 40), bounds: canvas, pixelSize: mac, zoom: 0) == .zero)
    }

    @Test("unzoomed, the picture's corners and centre are the Mac's")
    func fitted() throws {
        let picture = CanvasGeometry.videoRect(bounds: canvas, pixelSize: mac)
        #expect(picture == CGRect(x: 0, y: 275, width: 400, height: 250))
        expectClose(try touch(CGPoint(x: 200, y: 400)), 0.5, 0.5)
        expectClose(try touch(CGPoint(x: 0, y: 275)), 0, 0)
        expectClose(try touch(CGPoint(x: 400, y: 525)), 1, 1)
        expectClose(try touch(CGPoint(x: 100, y: 337.5)), 0.25, 0.25)
    }

    @Test("a touch on the letterbox bars stops at the picture's edge")
    func letterboxClamps() throws {
        expectClose(try touch(CGPoint(x: 200, y: 10)), 0.5, 0)
        expectClose(try touch(CGPoint(x: 200, y: 790)), 0.5, 1)
    }

    @Test("zoomed about the centre, the centre stays put and the rest spreads by the zoom")
    func zoomed() throws {
        expectClose(try touch(CGPoint(x: 200, y: 400), zoom: 2), 0.5, 0.5)
        // 100 points left of centre at 2x is 50 points of picture, an eighth of its 400-point width.
        expectClose(try touch(CGPoint(x: 100, y: 400), zoom: 2), 0.375, 0.5)
        // 62.5 points below centre at 2x is 31.25 of the 250-point-tall picture.
        expectClose(try touch(CGPoint(x: 200, y: 462.5), zoom: 2), 0.5, 0.625)
    }

    @Test("panned, the touch lands on what was moved under it")
    func zoomedAndPanned() throws {
        // At 2x, moving the picture 100 points right brings what was 50 points left of centre under the centre.
        expectClose(try touch(CGPoint(x: 200, y: 400), zoom: 2, pan: CGSize(width: 100, height: 0)), 0.375, 0.5)
        // Moving it up by 125 at 3x brings a sixth of the picture's height below centre under the finger.
        let point = try touch(CGPoint(x: 200, y: 400), zoom: 3, pan: CGSize(width: 0, height: -125))
        expectClose(point, 0.5, 0.5 + 125.0 / 3 / 250)
    }

    @Test(
        "a spot drawn on the picture is the spot a touch there sends, at every zoom and pan",
        arguments: [(1.0, 0.0, 0.0), (1.5, 40, -30), (2, -180, 90), (4.25, 600, 300)]
    )
    func drawingAndTouchAgree(zoom: Double, panX: Double, panY: Double) throws {
        let pan = CGSize(width: panX, height: panY)
        let zoom = CGFloat(zoom)
        let centre = CGPoint(x: canvas.width / 2, y: canvas.height / 2)
        let transform = CanvasGeometry.layerTransform(zoom: zoom, pan: pan)
        let picture = CanvasGeometry.videoRect(bounds: canvas, pixelSize: mac)
        for x in stride(from: 0.0, through: 1.0, by: 0.125) {
            for y in stride(from: 0.0, through: 1.0, by: 0.125) {
                // Where the picture's (x, y) is drawn: the layer's transform applies about the view's centre.
                let unzoomed = CGPoint(x: picture.minX + x * picture.width, y: picture.minY + y * picture.height)
                let moved = CGPoint(x: unzoomed.x - centre.x, y: unzoomed.y - centre.y).applying(transform)
                let drawn = CGPoint(x: moved.x + centre.x, y: moved.y + centre.y)

                expectClose(try touch(drawn, zoom: zoom, pan: pan), x, y)
                let mapped = try #require(CanvasGeometry.point(normalized: NormalizedPoint(x: x, y: y), bounds: canvas, pixelSize: mac, zoom: zoom, pan: pan))
                #expect(abs(mapped.x - drawn.x) < 1e-6 && abs(mapped.y - drawn.y) < 1e-6)
            }
        }
    }

    @Test("a picture taller than the canvas is pillarboxed instead, and maps the same way")
    func pillarboxed() throws {
        let portraitMac = CGSize(width: 1000, height: 4000)
        let picture = CanvasGeometry.videoRect(bounds: canvas, pixelSize: portraitMac)
        #expect(picture == CGRect(x: 100, y: 0, width: 200, height: 800))
        let point = try #require(CanvasGeometry.normalized(point: CGPoint(x: 150, y: 200), bounds: canvas, pixelSize: portraitMac, zoom: 1, pan: .zero))
        expectClose(point, 0.25, 0.25)
    }

    @Test("no size or zoom yet sends nothing rather than a guess")
    func nothingToMapOnto() {
        #expect(CanvasGeometry.normalized(point: .zero, bounds: .zero, pixelSize: mac, zoom: 1, pan: .zero) == nil)
        #expect(CanvasGeometry.normalized(point: .zero, bounds: canvas, pixelSize: mac, zoom: 0, pan: .zero) == nil)
    }
}
