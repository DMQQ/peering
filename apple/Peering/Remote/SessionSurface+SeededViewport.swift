#if DEBUG
import CoreGraphics
import PeeringKit
import SwiftUI

extension SessionSurface {
    /// Store captures: `-Peering.seedPicture <path>` draws a still where the pretend Mac would stream its screen.
    @ViewBuilder var seededPicture: some View {
        if AgentSeed.wantsFakeMac, let path = UserDefaults.standard.string(forKey: "Peering.seedPicture"), let image = UIImage(contentsOfFile: path) {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .scaleEffect(effectiveZoom)
                .offset(pan)
                .padding(.leading, pictureSideInsets?.leading ?? 0)
                .padding(.trailing, pictureSideInsets?.trailing ?? 0)
                .ignoresSafeArea()
                .allowsHitTesting(false)
        }
    }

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
