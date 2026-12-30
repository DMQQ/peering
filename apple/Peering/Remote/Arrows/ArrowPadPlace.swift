import PeeringKit
import SwiftUI

/// Where the card stands against its button: pointing at it, and no further along the dock than the dock's own ends.
struct ArrowPadPlace {
    enum Side {
        /// `lift` is how far over the button's top the card starts.
        case above(lift: CGFloat)
        /// To the left of a rail on the right.
        case beside
    }

    let origin: CGPoint
    let tipOffset: CGFloat
    let scaleAnchor: UnitPoint

    /// Nil when the button is scrolled out of its row.
    init?(button: CGRect, host: CGSize, card: CGSize, side: Side) {
        switch side {
        case .above(let lift):
            guard (0...host.width).contains(button.midX) else { return nil }
            let along = RailCallout(anchor: button.midX, height: host.width, margin: 0)
            tipOffset = along.tipOffset(cardHeight: card.width)
            origin = CGPoint(x: along.top(cardHeight: card.width), y: button.minY - lift - card.height)
            scaleAnchor = UnitPoint(x: 0.5 + tipOffset / card.width, y: 1)
        case .beside:
            guard (0...host.height).contains(button.midY) else { return nil }
            let along = RailCallout(anchor: button.midY, height: host.height, margin: 0)
            tipOffset = along.tipOffset(cardHeight: card.height)
            origin = CGPoint(x: Self.railOverlap - card.width, y: along.top(cardHeight: card.height))
            scaleAnchor = UnitPoint(x: 1, y: 0.5 + tipOffset / card.height)
        }
    }

    /// Over a key row, whose keys stand in from its glass, so the tip ends on the glass and not on the key.
    static let stripLift: CGFloat = 6
    private static let railOverlap: CGFloat = 4
}
