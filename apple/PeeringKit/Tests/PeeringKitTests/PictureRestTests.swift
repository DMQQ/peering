import CoreGraphics
import Testing

@testable import PeeringKit

@Suite("Where the picture rests under a cover")
struct PictureRestTests {
    private let canvas = CGSize(width: 400, height: 800)
    /// A 16:10 desktop: fitted to the width it is 400 by 250 and sits 275 from the top.
    private let desktop = CGSize(width: 1600, height: 1000)

    private func scene(base: CGFloat = 1, gap: CGFloat? = 8) -> PictureRest.Scene {
        PictureRest.Scene(canvas: canvas, pixelSize: desktop, baseScale: base, topInset: 60, restingGap: gap)
    }

    private func place(
        _ heading: PictureViewport, applied: CGFloat = 0, cover: CGFloat?, base: CGFloat = 1, gap: CGFloat? = 8
    ) -> PictureRest? {
        PictureRest.place(heading: heading, zoomedLift: applied, coverTop: cover, scene: scene(base: base, gap: gap), clamp: { $0 })
    }

    @Test("a fitted picture goes above the sheet whatever pan it was left with")
    func fittedIsPlacedOutright() throws {
        let fresh = try #require(place(PictureViewport(zoom: 1, pan: .zero), cover: 500))
        let stale = try #require(place(PictureViewport(zoom: 1, pan: CGSize(width: 0, height: -140)), cover: 500))
        #expect(fresh.viewport.pan.height < 0)
        // The second open of a sheet pushed the picture too far because the pan it started from was counted again.
        #expect(stale.viewport.pan.height == fresh.viewport.pan.height)
    }

    @Test("a fitted picture comes back to the middle when the cover goes, whatever lift was remembered")
    func fittedReturnsToCentre() throws {
        let rest = try #require(place(PictureViewport(zoom: 1, pan: CGSize(width: 0, height: -120)), applied: 90, cover: nil))
        #expect(rest.viewport.pan.height == 0)
        #expect(rest.zoomedLift == 0)
    }

    @Test("the horizontal pan and the zoom of the move in progress are kept")
    func keepsZoomAndWidth() throws {
        let rest = try #require(place(PictureViewport(zoom: 0.5, pan: CGSize(width: 12, height: 0)), cover: 500))
        #expect(rest.viewport.zoom == 0.5)
        #expect(rest.viewport.pan.width == 12)
    }

    @Test("a cover that leaves no room for the picture lifts it only to the safe area")
    func tallCoverStopsAtTheTop() throws {
        let rest = try #require(place(PictureViewport(zoom: 1, pan: .zero), cover: 150))
        // Drawn top is 275; it can rise to the 60 point inset and no further.
        #expect(abs(rest.viewport.pan.height - -(275 - 60)) < 0.001)
    }

    @Test("with no gap the keyboard bar centres the picture in the room above it")
    func keyboardCentres() throws {
        let rest = try #require(place(PictureViewport(zoom: 1, pan: .zero), cover: 600, gap: nil))
        // Room is 60 to 600, the picture 250 tall: it starts 145 into the room, so 205 from the top.
        #expect(abs(rest.viewport.pan.height - -(275 - 205)) < 0.001)
    }

    @Test("a picture already high enough is not pushed down to the sheet")
    func neverLowered() throws {
        let rest = try #require(place(PictureViewport(zoom: 1, pan: .zero), cover: 780))
        #expect(rest.viewport.pan.height == 0)
    }

    @Test("a zoomed picture is raised relative to its pan and the lift is remembered")
    func zoomedRemembersTheLift() throws {
        let heading = PictureViewport(zoom: 2, pan: CGSize(width: 0, height: 300))
        let rest = try #require(place(heading, cover: 500))
        #expect(rest.zoomedLift > 0)
        #expect(rest.viewport.pan.height == heading.pan.height - rest.zoomedLift)
    }

    @Test("a zoomed picture gives the remembered lift back, clamped, when the cover goes")
    func zoomedGivesItBack() throws {
        let raised = PictureViewport(zoom: 2, pan: CGSize(width: 0, height: 200))
        let rest = try #require(PictureRest.place(
            heading: raised, zoomedLift: 100, coverTop: nil, scene: scene(), clamp: { CGSize(width: $0.width, height: min($0.height, 250)) }
        ))
        #expect(rest.viewport.pan.height == 250)
        #expect(rest.zoomedLift == 0)
    }

    @Test("a zoomed picture nothing covers and nothing was lifted needs no move")
    func zoomedUntouched() {
        #expect(place(PictureViewport(zoom: 2, pan: CGSize(width: 5, height: 5)), cover: nil) == nil)
    }

    @Test("a picture filled to the screen counts as zoomed, not fitted")
    func fillIsZoomed() throws {
        let rest = try #require(place(PictureViewport(zoom: 1, pan: .zero), cover: 500, base: 1.5))
        #expect(rest.zoomedLift >= 0)
        #expect(PictureRest.fittedLift(zoom: 1, coverTop: 500, scene: scene(base: 1.5)) == nil)
    }

    @Test("no fitted lift without a cover")
    func noCoverNoLift() {
        #expect(PictureRest.fittedLift(zoom: 1, coverTop: nil, scene: scene()) == nil)
    }
}
