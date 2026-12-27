import CoreGraphics

/// How large the Mac on the connecting and reconnecting screens is drawn between the words above and below it, or that it is not drawn. With a keyboard up, on a small phone or at a large text size the room shrank to nothing and the Mac became a speck over the first step.
public enum StageMacFit {
    /// The display's height below which the Mac is left out: the mark on its screen is 58 points across and needs a margin to read as being on a screen.
    public static let smallestDisplayHeight: CGFloat = 96
    /// The whole drawing, bezel and base included, against its display.
    public static let frameToDisplay: CGFloat = 1.12
    /// The air kept between the words and the Mac.
    public static let gap: CGFloat = 12

    /// The room the words need, given what they measure: `fixed` while they fit in it, which keeps the Mac the same size on both screens at ordinary text sizes, and their own height with ``gap`` once they have outgrown it.
    public static func reserve(measured: CGFloat, fixed: CGFloat) -> CGFloat {
        measured > fixed ? measured + gap : fixed
    }

    /// - Parameters:
    ///   - isBeside: a sideways phone, where the words are beside the Mac and reserve nothing above or below it.
    /// - Returns: the display's height for a Mac centred in `size`, nil when the room is less than the smallest Mac.
    public static func displayHeight(
        in size: CGSize, topReserve: CGFloat, bottomReserve: CGFloat, aspect: CGFloat, isBeside: Bool
    ) -> CGFloat? {
        let height: CGFloat
        if isBeside {
            height = min(size.width * 0.44 / aspect, size.height * 0.72 / frameToDisplay)
        } else {
            // Centred whatever the two reserves are, so the smaller half decides.
            let halfRoom = size.height / 2 - max(topReserve, bottomReserve)
            height = min(size.width * 0.84 / aspect, halfRoom * 2 / frameToDisplay)
        }
        return height >= smallestDisplayHeight ? height : nil
    }

    /// Whether a mark `diameter` across fits at the middle of `size` when there is no Mac to carry it.
    public static func markFits(diameter: CGFloat, in size: CGSize, topReserve: CGFloat, bottomReserve: CGFloat, isBeside: Bool) -> Bool {
        isBeside || size.height / 2 - max(topReserve, bottomReserve) >= diameter / 2
    }
}
