import CoreGraphics

/// The smaller modes a virtual display offers for the phone's size slider: the same shape in fewer pixels, so everything on it is drawn larger.
public enum VirtualDisplayTextSizes {
    /// Each step's share of the display's own sides. Step 0, the display as made, is not listed.
    private static let shares: [CGFloat] = [0.85, 0.72, 0.6]

    public static var stepCount: Int { shares.count }

    /// Sides are kept even for the video encoder. A step past the last stays on the last.
    public static func size(of full: CGSize, step: Int) -> CGSize {
        guard step > 0 else { return full }
        let share = shares[min(step, shares.count) - 1]
        return CGSize(width: even(full.width * share), height: even(full.height * share))
    }

    private static func even(_ side: CGFloat) -> CGFloat { (side / 2).rounded() * 2 }
}
