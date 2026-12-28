import CoreGraphics
import RemoteCore
import Testing

@testable import PeeringKit

@Suite("The part of the picture nothing covers")
struct PictureVisibleAreaTests {
    private func bottom(cover: CGFloat? = nil, dock: CGFloat? = nil, dockShowing: Bool = true) -> CGFloat {
        PictureVisibleArea.bottom(canvasHeight: 800, coverTop: cover, dockTop: dock, dockIsShowing: dockShowing)
    }

    @Test("with nothing at the foot it runs to the bottom of the canvas")
    func nothingAtTheFoot() {
        #expect(bottom() == 800)
    }

    @Test("a sheet or the keyboard bar ends it at its top")
    func coverEndsIt() {
        #expect(bottom(cover: 500) == 500)
    }

    @Test("the dock floating over the picture ends it at the dock's top")
    func dockEndsIt() {
        #expect(bottom(dock: 700) == 700)
    }

    @Test("a dock that is not showing does not count, whatever frame it left behind")
    func hiddenDockLeavesNoEdge() {
        #expect(bottom(dock: 700, dockShowing: false) == 800)
        #expect(bottom(cover: 760, dock: 700, dockShowing: false) == 760)
    }

    @Test("of a sheet and the dock, the higher one is the edge")
    func theHigherOneWins() {
        #expect(bottom(cover: 500, dock: 700) == 500)
        #expect(bottom(cover: 760, dock: 700) == 700)
    }

    @Test("a frame that is not inside the canvas is no edge")
    func framesOffTheCanvas() {
        #expect(bottom(cover: 0, dock: 0) == 800)
        #expect(bottom(cover: -20, dock: 900) == 800)
        #expect(bottom(cover: 800, dock: 800) == 800)
    }

    @Test("upright the pill and the tabs float over the picture, so it starts under them")
    func uprightStartsUnderTheChrome() {
        #expect(PictureVisibleArea.top(safeTop: 59, chromeBottom: 150, isSideways: false) == 150)
    }

    @Test("the safe area's top stands in for chrome that is not reported or sits inside it")
    func uprightNeverAboveTheSafeArea() {
        #expect(PictureVisibleArea.top(safeTop: 59, chromeBottom: nil, isSideways: false) == 59)
        #expect(PictureVisibleArea.top(safeTop: 59, chromeBottom: 40, isSideways: false) == 59)
    }

    @Test("sideways the pill stands in a rail beside the picture, so it starts at the safe area's top")
    func sidewaysStartsAtTheSafeArea() {
        #expect(PictureVisibleArea.top(safeTop: 0, chromeBottom: 210, isSideways: true) == 0)
        #expect(PictureVisibleArea.top(safeTop: 21, chromeBottom: 210, isSideways: true) == 21)
    }

    @Test("upright, a pointer steered under the dock brings the picture up from under it")
    func pointerUnderTheDockIsFollowed() {
        let canvas = CGSize(width: 400, height: 800)
        // 250 tall at three times is 750, drawn from 25 to 775: its foot is under a dock that starts at 700.
        let visibleBottom = PictureVisibleArea.bottom(canvasHeight: canvas.height, coverTop: nil, dockTop: 700, dockIsShowing: true)
        let follow = PointerFollow(
            canvas: canvas, pixelSize: CGSize(width: 1600, height: 1000), baseScale: 1,
            visible: CGRect(x: 0, y: 0, width: canvas.width, height: visibleBottom)
        )
        let travel = follow.travel(showing: NormalizedPoint(x: 0.5, y: 1), at: PictureViewport(zoom: 3, pan: .zero))
        #expect(travel == CGSize(width: 0, height: -75))
    }
}
