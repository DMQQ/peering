import CoreGraphics
import Testing

@testable import PeeringKit

@Suite("A display encoded at another size")
struct PictureIdentityShapeTests {
    private func display(_ width: Int, _ height: Int) -> PictureIdentity {
        PictureIdentity(sourceID: "display:1", pixelSize: CGSize(width: width, height: height), contentMovesOnItsOwn: false)
    }

    @Test("keeps the zoom when only the size changes, as on a lane or quality switch")
    func sameShapeKeepsTheZoom() {
        #expect(display(3024, 1964).change(to: display(1512, 982)) == .resized)
    }

    @Test("resets the zoom when the shape changes")
    func newShapeResetsTheZoom() {
        #expect(display(3024, 1964).change(to: display(1920, 1080)) == .replaced)
    }
}
