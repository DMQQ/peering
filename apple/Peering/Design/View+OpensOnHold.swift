import SwiftUI

extension View {
    /// Holding the button opens its card, and the same finger can slide on to a row and lift there. `open` answers whether a card came up.
    func opensOnHold(picking board: SlidePick, open: @escaping () -> Bool) -> some View {
        modifier(OpensOnHold(board: board, open: open))
    }
}

private struct OpensOnHold: ViewModifier {
    let board: SlidePick
    let open: () -> Bool

    /// The card opens under the finger, so until it has moved this far the row it happens to be on is not one it chose.
    private static let slop: CGFloat = 12

    @State private var hasOpened = false
    @State private var start: CGPoint?
    @State private var isSliding = false

    func body(content: Content) -> some View {
        content
            .gesture(HoldAndSlide(
                began: {
                    start = nil
                    isSliding = false
                    hasOpened = open()
                },
                moved: slide,
                lifted: { if hasOpened { board.release() } },
                cancelled: { board.cancel() }
            ))
            .sensoryFeedback(.impact(weight: .medium), trigger: hasOpened) { _, opened in opened }
    }

    private func slide(to point: CGPoint) {
        guard hasOpened else { return }
        guard let start else { return start = point }
        if !isSliding { isSliding = hypot(point.x - start.x, point.y - start.y) > Self.slop }
        if isSliding { board.slide(to: point) }
    }
}
