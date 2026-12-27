import SwiftUI

/// The steps and the buttons of a connecting or reconnecting screen, as its two subviews. The steps start at the top of a block at least `minHeight` tall, so they begin at the same place however many there are, and the buttons rest on its bottom edge. The block grows with the text size; offered less than it wants, it gives the steps what is left, where they scroll, so the buttons are never pushed off or drawn over.
struct LinkStageBlock: Layout {
    var minHeight: CGFloat
    var spacing: CGFloat = 10

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0
        let unbounded = ProposedViewSize(width: width, height: nil)
        let content = subviews.map { $0.sizeThatFits(unbounded).height }.reduce(0, +) + spacing
        let wanted = max(minHeight, content)
        return CGSize(width: width, height: min(wanted, proposal.height ?? wanted))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 2 else { return }
        let buttons = subviews[1].sizeThatFits(ProposedViewSize(width: bounds.width, height: nil))
        let stepsRoom = max(bounds.height - buttons.height - spacing, 0)
        subviews[0].place(
            at: CGPoint(x: bounds.midX, y: bounds.minY), anchor: .top,
            proposal: ProposedViewSize(width: bounds.width, height: stepsRoom)
        )
        subviews[1].place(
            at: CGPoint(x: bounds.midX, y: bounds.maxY), anchor: .bottom,
            proposal: ProposedViewSize(width: bounds.width, height: buttons.height)
        )
    }
}
