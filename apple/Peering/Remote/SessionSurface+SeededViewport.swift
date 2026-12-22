#if DEBUG
import CoreGraphics
import PeeringKit
import Foundation

extension SessionSurface {
    /// UI tests start the pretend Mac's picture at a known zoom and pan, which XCUITest cannot reach by gesture: it has no two-finger drag. Applied once the picture is up, since a new picture resets both.
    func applySeededViewport() {
        let defaults = UserDefaults.standard
        guard AgentSeed.wantsFakeMac, defaults.object(forKey: "Peering.seedPictureZoom") != nil else { return }
        let offsets = (defaults.string(forKey: "Peering.seedPicturePan") ?? "").split(separator: ",").compactMap { Double($0) }
        let pan = offsets.count == 2 ? CGSize(width: offsets[0], height: offsets[1]) : .zero
        movePicture { $0.place(PictureViewport(zoom: CGFloat(defaults.double(forKey: "Peering.seedPictureZoom")), pan: pan)) }
    }
}
#endif
