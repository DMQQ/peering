import SwiftUI

/// A passage quoted in a message, on a card of its own above the words said about it. Filled, as every card is, with no border.
struct AgentQuoteCard: View {
    let text: String
    /// Set in the composer, where the quote can still be taken back; nil once it is sent.
    var remove: (() -> Void)?
    @State private var isExpanded = false

    private static let collapsedLines = 4

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "quote.opening")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white.opacity(0.45))
                .padding(.top, 3)
            Text(text)
                .font(.system(size: 13.5))
                .foregroundStyle(.white.opacity(0.7))
                .lineSpacing(2)
                .lineLimit(isExpanded ? nil : Self.collapsedLines)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let remove {
                Button(action: remove) {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.white.opacity(0.7))
                        .frame(width: 22, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Remove the quote")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .onTapGesture { withAnimation(Motion.settle) { isExpanded.toggle() } }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Quoted: \(text)")
    }
}

#if DEBUG
#Preview("Long quote, and a short one") {
    VStack(spacing: 12) {
        AgentQuoteCard(text: "I changed the discount rule so orders over $100 get 10% off, except for items already on sale, and kept the old rate for orders placed before today so nobody is charged more than they were quoted.")
        AgentQuoteCard(text: "Done.", remove: {})
    }
    .padding()
    .agentPreviewCanvas()
}
#endif
