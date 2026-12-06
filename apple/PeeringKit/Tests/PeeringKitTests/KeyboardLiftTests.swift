import CoreGraphics
import Testing

@testable import PeeringKit

@Suite("Moving a fitted picture up for the keyboard")
struct KeyboardLiftTests {
    private let phone = CGSize(width: 402, height: 874)

    @Test("a 16:10 picture on a portrait phone moves its top to the safe area")
    func widePictureMovesUp() {
        // 402 wide at 16:10 draws 251.25 high, so its top sits at 311.375.
        let lift = CanvasViewport.keyboardLift(canvas: phone, pixelSize: CGSize(width: 1600, height: 1000), effectiveZoom: 1, topInset: 62)
        #expect(lift == 249.375)
    }

    @Test("a picture that fills the height, or one zoomed in, stays put")
    func fullHeightOrZoomedStays() {
        let tall = CanvasViewport.keyboardLift(canvas: phone, pixelSize: CGSize(width: 402, height: 874), effectiveZoom: 1, topInset: 62)
        let zoomed = CanvasViewport.keyboardLift(canvas: phone, pixelSize: CGSize(width: 1600, height: 1000), effectiveZoom: 2, topInset: 62)
        #expect(tall == 0)
        #expect(zoomed == 0)
    }
}
