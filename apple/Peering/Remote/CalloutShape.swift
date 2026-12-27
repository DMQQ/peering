import SwiftUI

/// A rounded card with a triangle under it, one outline so the glass runs through both.
nonisolated struct CalloutShape: InsettableShape {
    /// The tip, measured across from the card's middle.
    var tipOffset: CGFloat
    var cornerRadius: CGFloat = 24
    var hasTip = true
    private var inset: CGFloat = 0

    /// Lets the tip slide to the next icon instead of jumping there.
    var animatableData: CGFloat {
        get { tipOffset }
        set { tipOffset = newValue }
    }

    static let tipHeight: CGFloat = 10
    private static let tipWidth: CGFloat = 24

    init(tipOffset: CGFloat, hasTip: Bool = true) {
        self.tipOffset = tipOffset
        self.hasTip = hasTip
    }

    /// The card is `rect` less the tip's height at the bottom.
    func path(in rect: CGRect) -> Path {
        let area = rect.insetBy(dx: inset, dy: inset)
        guard hasTip else { return Path(roundedRect: area, cornerRadius: cornerRadius, style: .continuous) }
        let body = CGRect(x: area.minX, y: area.minY, width: area.width, height: area.height - Self.tipHeight)
        // Clear of the corners, where a tip would break the curve.
        let reach = max(0, body.width / 2 - cornerRadius - Self.tipWidth / 2)
        let middle = body.midX + min(max(tipOffset, -reach), reach)
        var tip = Path()
        tip.move(to: CGPoint(x: middle - Self.tipWidth / 2, y: body.maxY - 1))
        tip.addLine(to: CGPoint(x: middle + Self.tipWidth / 2, y: body.maxY - 1))
        tip.addQuadCurve(to: CGPoint(x: middle, y: area.maxY), control: CGPoint(x: middle + 4, y: body.maxY + 2))
        tip.addQuadCurve(to: CGPoint(x: middle - Self.tipWidth / 2, y: body.maxY - 1), control: CGPoint(x: middle - 4, y: body.maxY + 2))
        tip.closeSubpath()
        return Path(roundedRect: body, cornerRadius: cornerRadius, style: .continuous).union(tip)
    }

    func inset(by amount: CGFloat) -> CalloutShape {
        var shape = self
        shape.inset += amount
        return shape
    }
}
