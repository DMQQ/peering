import CoreGraphics
import PeeringKit

extension VirtualDisplay {
    /// The pixel size the display should be at for its orientation and the phone's size choice.
    func modeSize(landscape: Bool) -> CGSize {
        VirtualDisplayTextSizes.size(of: landscape ? landscapePixelSize : portraitPixelSize, step: textStep)
    }

    /// Returns true when the mode changed, so the caller re-reads the stream's size.
    @discardableResult
    func setTextStep(_ step: Int) -> Bool {
        let wanted = min(max(step, 0), VirtualDisplayTextSizes.stepCount)
        guard wanted != textStep else { return false }
        let previous = textStep
        textStep = wanted
        guard Self.applyMode(displayID, size: modeSize(landscape: isLandscape)) else {
            textStep = previous
            return false
        }
        return true
    }
}
