import CoreGraphics
import RemoteCore
import Testing

@testable import PeeringKit

struct CaretFollowTests {
    /// A 1512 by 982 point MacBook screen on a portrait iPhone, with the keyboard covering everything under 460.
    private func follow(pointWidth: CGFloat = 1512) -> CaretFollow {
        CaretFollow(
            canvas: CGSize(width: 393, height: 852),
            pixelSize: CGSize(width: 3024, height: 1964),
            pointSize: CGSize(width: pointWidth, height: pointWidth * 982 / 1512),
            baseScale: 1,
            visible: CGRect(x: 0, y: 60, width: 393, height: 400),
            margin: .zero
        )
    }

    private let fitted = PictureViewport(zoom: 1, pan: .zero)

    private func drawn(_ caret: NormalizedPoint, at viewport: PictureViewport) -> CGPoint? {
        CanvasGeometry.point(
            normalized: caret,
            bounds: CGSize(width: 393, height: 852),
            pixelSize: CGSize(width: 3024, height: 1964),
            zoom: viewport.zoom,
            pan: viewport.pan
        )
    }

    @Test func aFittedPictureZoomsToReadableTextWithTheCaretInTheMiddle() throws {
        let caret = NormalizedPoint(x: 0.3, y: 0.6)
        let placed = try #require(follow().viewport(showing: caret, from: fitted))
        let point = try #require(drawn(caret, at: placed))
        let readableZoom: CGFloat = 0.75 * 1512 / 393
        #expect(abs(placed.zoom - readableZoom) < 0.001)
        #expect(abs(point.x - 196.5) < 0.5)
        #expect(abs(point.y - 260) < 0.5)
    }

    @Test func aCaretAlreadyShownLeavesThePictureAlone() throws {
        let caret = NormalizedPoint(x: 0.3, y: 0.6)
        let placed = try #require(follow().viewport(showing: caret, from: fitted))
        #expect(follow().viewport(showing: caret, from: placed) == nil)
        #expect(follow().viewport(showing: NormalizedPoint(x: 0.33, y: 0.6), from: placed) == nil)
    }

    @Test func aCaretPastTheSideMovesOnlyAcross() throws {
        let placed = try #require(follow().viewport(showing: NormalizedPoint(x: 0.3, y: 0.6), from: fitted))
        let further = NormalizedPoint(x: 0.45, y: 0.6)
        let moved = try #require(follow().viewport(showing: further, from: placed))
        let point = try #require(drawn(further, at: moved))
        #expect(moved.zoom == placed.zoom)
        #expect(moved.pan.height == placed.pan.height)
        #expect(abs(point.x - 196.5) < 0.5)
    }

    @Test func aZoomTheUserChoseIsKept() throws {
        let chosen = PictureViewport(zoom: 1.5, pan: .zero)
        let moved = try #require(follow().viewport(showing: NormalizedPoint(x: 0.9, y: 0.9), from: chosen))
        #expect(moved.zoom == 1.5)
    }

    @Test func aPictureAlreadyReadableIsNotZoomed() {
        // A screen 300 points wide is drawn larger than its own points when fitted, and this caret sits in the middle of what is visible.
        #expect(follow(pointWidth: 300).viewport(showing: NormalizedPoint(x: 0.5, y: 0.2), from: fitted) == nil)
    }

    @Test func aCaretInTheCornerStaysWithinThePanLimit() throws {
        let placed = try #require(follow().viewport(showing: NormalizedPoint(x: 0, y: 0), from: fitted))
        let limit = CanvasViewport.panLimit(
            canvas: CGSize(width: 393, height: 852),
            picture: CanvasGeometry.videoRect(bounds: CGSize(width: 393, height: 852), pixelSize: CGSize(width: 3024, height: 1964)).size,
            effectiveZoom: placed.zoom,
            margin: .zero
        )
        #expect(abs(placed.pan.width) <= limit.width)
        #expect(abs(placed.pan.height) <= limit.height)
    }
}
