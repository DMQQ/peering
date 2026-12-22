import CoreGraphics

/// The room a phone held sideways keeps at each side for its rails. iOS reserves the sensor housing's width on both sides though it sits on one, so the trailing rail leaves that margin when the housing is on the other.
public struct LandscapeSideInsets: Equatable, Sendable {
    /// From the screen's left edge to where the picture may start.
    public let leading: CGFloat
    /// From the screen's right edge to where the picture must stop.
    public let trailing: CGFloat
    /// How far past the safe area the trailing rail moves.
    public let trailingRailOutset: CGFloat
    /// What the trailing rail keeps to the edge of the area it is laid out in.
    public let trailingRailPadding: CGFloat

    public init(safeLeading: CGFloat, safeTrailing: CGFloat, housingIsTrailing: Bool, railWidth: CGFloat, gap: CGFloat, edgeGap: CGFloat) {
        let column = gap + railWidth + gap
        trailingRailOutset = housingIsTrailing ? 0 : safeTrailing
        leading = safeLeading + column
        // At the screen's edge the rail needs more than the usual gap, or the display's rounded corner cuts into it.
        trailingRailPadding = trailingRailOutset > 0 ? edgeGap : gap
        trailing = safeTrailing - trailingRailOutset + gap + railWidth + trailingRailPadding
    }

    /// The room a picture takes at each side. The space between the rails is off the screen's middle, so a picture narrow enough to clear both while centred stays centred.
    public func around(pictureSize: CGSize?, screen: CGSize) -> (leading: CGFloat, trailing: CGFloat) {
        let widest = max(leading, trailing)
        guard let pictureSize, pictureSize.width > 0, pictureSize.height > 0,
              screen.height * pictureSize.width / pictureSize.height <= screen.width - widest * 2
        else { return (leading, trailing) }
        return (widest, widest)
    }
}
