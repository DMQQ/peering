import SwiftUI

/// A rounded card with a triangle on one edge, one outline so the glass runs through both.
nonisolated struct CalloutShape: InsettableShape {
    /// The edge the tip stands on: under a card over the dock, on the side of one beside a rail.
    nonisolated enum TipEdge {
        case bottom
        case leading
        case trailing

        var padded: Edge.Set {
            switch self {
            case .bottom: .bottom
            case .leading: .leading
            case .trailing: .trailing
            }
        }
    }

    /// The tip, measured along its edge from the card's middle.
    var tipOffset: CGFloat
    var cornerRadius: CGFloat = 24
    var hasTip = true
    var edge = TipEdge.bottom
    private var inset: CGFloat = 0

    /// Lets the tip slide to the next icon instead of jumping there.
    var animatableData: CGFloat {
        get { tipOffset }
        set { tipOffset = newValue }
    }

    static let tipHeight: CGFloat = 10
    private static let tipWidth: CGFloat = 24

    init(tipOffset: CGFloat, hasTip: Bool = true, edge: TipEdge = .bottom) {
        self.tipOffset = tipOffset
        self.hasTip = hasTip
        self.edge = edge
    }

    /// The card is `rect` less the tip's height on the tip's edge.
    func path(in rect: CGRect) -> Path {
        let area = rect.insetBy(dx: inset, dy: inset)
        guard hasTip else { return Path(roundedRect: area, cornerRadius: cornerRadius, style: .continuous) }
        let isBottom = edge == .bottom
        let body = isBottom
            ? CGRect(x: area.minX, y: area.minY, width: area.width, height: area.height - Self.tipHeight)
            : CGRect(x: area.minX + (edge == .leading ? Self.tipHeight : 0), y: area.minY, width: area.width - Self.tipHeight, height: area.height)
        // Clear of the corners, where a tip would break the curve.
        let reach = max(0, (isBottom ? body.width : body.height) / 2 - cornerRadius - Self.tipWidth / 2)
        let middle = (isBottom ? body.midX : body.midY) + min(max(tipOffset, -reach), reach)
        // `along` runs down the tip's edge and `out` away from the card, so one drawing serves both edges.
        func point(_ along: CGFloat, _ out: CGFloat) -> CGPoint {
            switch edge {
            case .bottom: CGPoint(x: along, y: body.maxY + out)
            case .leading: CGPoint(x: body.minX - out, y: along)
            case .trailing: CGPoint(x: body.maxX + out, y: along)
            }
        }
        let half = Self.tipWidth / 2
        var tip = Path()
        tip.move(to: point(middle - half, -1))
        tip.addLine(to: point(middle + half, -1))
        tip.addQuadCurve(to: point(middle, Self.tipHeight), control: point(middle + 4, 2))
        tip.addQuadCurve(to: point(middle - half, -1), control: point(middle - 4, 2))
        tip.closeSubpath()
        return Path(roundedRect: body, cornerRadius: cornerRadius, style: .continuous).union(tip)
    }

    func inset(by amount: CGFloat) -> CalloutShape {
        var shape = self
        shape.inset += amount
        return shape
    }
}
