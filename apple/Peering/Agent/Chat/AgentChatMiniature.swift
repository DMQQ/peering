import PeeringKit
import SwiftUI

/// The end of the chat drawn small: its newest rows laid out at phone width and scaled down, so a card in the tab grid looks like the chat it opens. A still picture that is redrawn when the card changes, not a scroll view following the stream.
struct AgentChatMiniature: View {
    let items: [AgentTranscriptItem]
    let isWorking: Bool

    @State private var expansion = ExpansionMemory()

    private static let designWidth: CGFloat = 393

    var body: some View {
        GeometryReader { geometry in
            let scale = geometry.size.width / Self.designWidth
            PinnedToEnd { rows }
                .frame(width: Self.designWidth, height: geometry.size.height / scale)
                .scaleEffect(scale, anchor: .topLeading)
                .frame(width: geometry.size.width, height: geometry.size.height, alignment: .topLeading)
                .clipped()
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Spaced and inset as the chat's own list, so the rows sit where they will when the chat opens.
    private var rows: some View {
        VStack(spacing: 10) {
            ForEach(items) { item in
                AgentTranscriptRow(item: item, expansion: expansion, canSend: false, resend: { _ in })
            }
            if isWorking { AgentThinkingRow() }
        }
        .padding(.horizontal, 14)
        .padding(.top, 24)
        .padding(.bottom, 12)
    }
}

/// Its one child at full height: from the top while it fits, and with its end on the bottom edge once it is taller, as a chat that follows its newest line.
private struct PinnedToEnd: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let content = subviews.first else { return }
        let height = content.sizeThatFits(ProposedViewSize(width: bounds.width, height: nil)).height
        let top = height > bounds.height ? bounds.maxY - height : bounds.minY
        content.place(at: CGPoint(x: bounds.minX, y: top), proposal: ProposedViewSize(width: bounds.width, height: height))
    }
}
