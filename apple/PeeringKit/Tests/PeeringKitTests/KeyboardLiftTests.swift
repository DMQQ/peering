import CoreGraphics
import Testing

@testable import PeeringKit

@Suite("Moving a fitted picture up for the keyboard")
struct KeyboardLiftTests {
    private let phone = CGSize(width: 402, height: 874)
    private let wide = CGSize(width: 1600, height: 1000)

    @Test("a 16:10 picture is centred in the space above the keyboard bar, not pushed to the top")
    func widePictureIsCentredAboveTheBar() {
        // 402 wide at 16:10 draws 251.25 high with its top at 311.375. The space runs 62 to 500, 438 high, so the top lands at 155.375.
        let lift = CanvasViewport.keyboardLift(canvas: phone, pixelSize: wide, effectiveZoom: 1, topInset: 62, visibleBottom: 500)
        #expect(lift == 156)
    }

    @Test("with a gap given, the picture rests that far above the sheet instead of floating in the middle")
    func pictureRestsAboveTheSheet() {
        // The picture draws 251.25 high with its top at 311.375; resting 10 above 500 puts its top at 238.75.
        let lift = CanvasViewport.keyboardLift(canvas: phone, pixelSize: wide, effectiveZoom: 1, topInset: 62, visibleBottom: 500, restingGap: 10)
        #expect(abs(lift - 72.625) < 0.001)
    }

    @Test("when the space is shorter than the picture, its top goes to the safe area")
    func shortSpaceMovesToTheTop() {
        let lift = CanvasViewport.keyboardLift(canvas: phone, pixelSize: wide, effectiveZoom: 1, topInset: 62, visibleBottom: 250)
        #expect(lift == 249.375)
    }

    @Test("a picture that fills the height, or one zoomed in, stays put")
    func fullHeightOrZoomedStays() {
        let tall = CanvasViewport.keyboardLift(canvas: phone, pixelSize: CGSize(width: 402, height: 874), effectiveZoom: 1, topInset: 62, visibleBottom: 500)
        let zoomed = CanvasViewport.keyboardLift(canvas: phone, pixelSize: wide, effectiveZoom: 2, topInset: 62, visibleBottom: 500)
        #expect(tall == 0)
        #expect(zoomed == 0)
    }

    @Test("a zoomed picture moves up by what the keyboard covers")
    func zoomedMovesByTheCoveredHeight() {
        // 4x draws 1005 high with its bottom at 939.5, 439.5 below the bar; the keyboard covers only 874 - 500 = 374.
        let lift = CanvasViewport.zoomedKeyboardLift(canvas: phone, pixelSize: wide, effectiveZoom: 4, panY: 0, visibleBottom: 500)
        #expect(lift == 374)
    }

    @Test("a zoomed picture stops when its bottom edge reaches the bar")
    func zoomedStopsAtItsBottomEdge() {
        let lift = CanvasViewport.zoomedKeyboardLift(canvas: phone, pixelSize: wide, effectiveZoom: 2, panY: 0, visibleBottom: 500)
        #expect(lift == 188.25)
    }
}
