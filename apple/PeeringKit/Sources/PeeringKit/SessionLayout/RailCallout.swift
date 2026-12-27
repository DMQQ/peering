import CoreGraphics

/// Where a card that opens beside a vertical rail stands: level with the control it belongs to, moved only as far as keeps it on screen, and still pointing back at that control.
public struct RailCallout: Equatable, Sendable {
    /// The control's middle, down from the top of the space the card may use.
    public var anchor: CGFloat
    public var height: CGFloat
    /// Kept clear above and below the card.
    public var margin: CGFloat

    public init(anchor: CGFloat, height: CGFloat, margin: CGFloat) {
        self.anchor = anchor
        self.height = height
        self.margin = margin
    }

    /// The tallest card that keeps the margin at both ends.
    public var room: CGFloat { max(0, height - margin * 2) }

    /// A card taller than the room starts at the top margin and is cut at the bottom, where a card pushed up would lose its heading.
    public func top(cardHeight: CGFloat) -> CGFloat {
        let lowest = max(margin, height - margin - cardHeight)
        return min(max(anchor - cardHeight / 2, margin), lowest)
    }

    /// The tip, down from the card's middle; above it when negative.
    public func tipOffset(cardHeight: CGFloat) -> CGFloat {
        anchor - (top(cardHeight: cardHeight) + cardHeight / 2)
    }
}
