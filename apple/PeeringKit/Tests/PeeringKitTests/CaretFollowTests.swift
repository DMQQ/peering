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
            visible: CGRect(x: 0, y: 60, width: 393, height: 400)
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

    @Test func typingPastTheEdgeSlidesThePictureOnlyAsFarAsTheCaretWent() throws {
        let placed = try #require(follow().viewport(showing: NormalizedPoint(x: 0.3, y: 0.6), from: fitted))
        let further = NormalizedPoint(x: 0.45, y: 0.6)
        let moved = try #require(follow().viewport(showing: further, from: placed))
        let point = try #require(drawn(further, at: moved))
        // 28% in from the right of the 393 points visible, not back to the middle.
        let edge: CGFloat = 393 * 0.72
        #expect(moved.zoom == placed.zoom)
        #expect(moved.pan.height == placed.pan.height)
        #expect(abs(point.x - edge) < 0.5)
    }

    @Test func aKeystrokeMidGlideMovesTheTargetOnFromWhereTheGlideIsHeading() throws {
        let placed = try #require(follow().viewport(showing: NormalizedPoint(x: 0.3, y: 0.6), from: fitted))
        let heading = try #require(follow().viewport(showing: NormalizedPoint(x: 0.45, y: 0.6), from: placed))
        let midGlide = PictureViewport(zoom: heading.zoom, pan: CGSize(width: (placed.pan.width + heading.pan.width) / 2, height: heading.pan.height))
        let next = try #require(follow().viewport(showing: NormalizedPoint(x: 0.46, y: 0.6), from: midGlide, heading: heading))
        #expect(next.pan.width < heading.pan.width)
    }

    @Test func aZoomTheUserChoseIsKept() throws {
        let chosen = PictureViewport(zoom: 1.5, pan: .zero)
        let moved = try #require(follow().viewport(showing: NormalizedPoint(x: 0.9, y: 0.9), from: chosen))
        #expect(moved.zoom == 1.5)
    }

    @Test func aPictureAlreadyReadableIsNotZoomed() {
        // A screen 300 points wide is drawn larger than its own points when fitted.
        let placed = follow(pointWidth: 300).viewport(showing: NormalizedPoint(x: 0.5, y: 0.2), from: fitted)
        #expect((placed?.zoom ?? 1) == 1)
    }

    @Test func aCaretAtTheMacsEdgeLeavesNoEmptySpaceInView() throws {
        let placed = try #require(follow().viewport(showing: NormalizedPoint(x: 0.02, y: 0.98), from: fitted))
        let picture = try #require(CanvasGeometry.rect(
            normalized: NormalizedRect(x: 0, y: 0, width: 1, height: 1),
            bounds: CGSize(width: 393, height: 852),
            pixelSize: CGSize(width: 3024, height: 1964),
            zoom: placed.zoom,
            pan: placed.pan
        ))
        #expect(picture.minX <= 0.001)
        #expect(picture.maxY >= 459.999)
    }

    @Test func aCaretAtTheMacsTopComesDownBelowChromeOverThePicture() throws {
        // A pill floating over the picture down to 112, as the status pill does in portrait.
        let follow = CaretFollow(
            canvas: CGSize(width: 393, height: 852),
            pixelSize: CGSize(width: 3024, height: 1964),
            pointSize: CGSize(width: 1512, height: 982),
            baseScale: 1,
            visible: CGRect(x: 0, y: 112, width: 393, height: 348)
        )
        let addressBar = NormalizedPoint(x: 0.3, y: 0.06)
        let placed = try #require(follow.viewport(showing: addressBar, from: fitted))
        let point = try #require(drawn(addressBar, at: placed))
        let picture = try #require(CanvasGeometry.rect(
            normalized: NormalizedRect(x: 0, y: 0, width: 1, height: 1),
            bounds: CGSize(width: 393, height: 852),
            pixelSize: CGSize(width: 3024, height: 1964),
            zoom: placed.zoom,
            pan: placed.pan
        ))
        #expect(abs(picture.minY - 112) < 0.5)
        #expect(point.y > 140)
    }

    @Test func aPictureShorterThanTheVisibleAreaIsCentredInIt() throws {
        let kept = PictureViewport(zoom: 1.2, pan: .zero)
        let placed = try #require(follow().viewport(showing: NormalizedPoint(x: 0.5, y: 0.5), from: kept))
        let picture = try #require(CanvasGeometry.rect(
            normalized: NormalizedRect(x: 0, y: 0, width: 1, height: 1),
            bounds: CGSize(width: 393, height: 852),
            pixelSize: CGSize(width: 3024, height: 1964),
            zoom: placed.zoom,
            pan: placed.pan
        ))
        #expect(abs(picture.midY - 260) < 0.5)
    }

    @Test func aCharacterTypedIsNotAJump() {
        #expect(!CaretFollow.isJump(from: NormalizedPoint(x: 0.30, y: 0.6), to: NormalizedPoint(x: 0.305, y: 0.6)))
        #expect(!CaretFollow.isJump(from: NormalizedPoint(x: 0.30, y: 0.6), to: NormalizedPoint(x: 0.30, y: 0.62)))
    }

    @Test func aCaretAcrossTheScreenIsAJump() {
        #expect(CaretFollow.isJump(from: NormalizedPoint(x: 0.30, y: 0.6), to: NormalizedPoint(x: 0.05, y: 0.6)))
        #expect(CaretFollow.isJump(from: NormalizedPoint(x: 0.30, y: 0.6), to: NormalizedPoint(x: 0.30, y: 0.1)))
    }
}
