import CoreImage
import UIKit

extension VideoHostView {
    var isSoftened: Bool { softenedLayer.opacity > 0 }

    /// Fades a blurred copy in over the still; `nil` takes it away at once. A copy of the frame rather than a visual effect view, which tints what it blurs.
    func soften(_ picture: CGImage?) {
        softenedLayer.removeAllAnimations()
        guard let picture, let blurred = Self.blurred(picture) else {
            softenedLayer.opacity = 0
            softenedLayer.contents = nil
            return
        }
        softenedLayer.contents = blurred
        softenedLayer.frame = stillView.bounds
        softenedLayer.opacity = 1
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 0
        fade.toValue = 1
        fade.duration = 0.25
        softenedLayer.add(fade, forKey: "soften")
    }

    private static let blurContext = CIContext()

    /// Blurred small and stretched back up, which the blur hides: a full-size pass would hold up the tap.
    private static func blurred(_ picture: CGImage) -> CGImage? {
        let scale = min(1, 480 / CGFloat(picture.width))
        let small = CIImage(cgImage: picture).transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let output = small.clampedToExtent().applyingGaussianBlur(sigma: 6).cropped(to: small.extent)
        return blurContext.createCGImage(output, from: small.extent)
    }
}
