import RemoteCore
import SwiftUI

/// Every open chat as a card, the way a browser lays out its tabs: tap one to go to it, the cross closes it, a chat that needs an answer is outlined in the state blue.
struct AgentChatSwitcher: View {
    let cards: [AgentCardDigest]
    let current: UUID
    let select: (UUID) -> Void
    let rename: (UUID) -> Void
    let close: (UUID) -> Void
    let done: () -> Void

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(cards) { card in
                        tile(card)
                    }
                }
                .padding(16)
            }
            .navigationTitle("Chats")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done", action: done) }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func tile(_ card: AgentCardDigest) -> some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        let waits = card.state == .awaitingApproval
        return Button { select(card.id) } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    AgentSessionStateMark(state: card.state)
                    Text(card.title)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(ColorPalette.ink)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .padding(.trailing, 26)
                Text((card.directory as NSString).lastPathComponent)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Text(card.preview ?? card.activity ?? "")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.6))
                    .lineLimit(4)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if waits {
                    Label("Waiting on you", systemImage: "hand.raised.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(ColorPalette.accent)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 150, alignment: .topLeading)
            .overlay {
                shape.strokeBorder(
                    waits ? AnyShapeStyle(ColorPalette.accent) : AnyShapeStyle(.white.opacity(card.id == current ? 0.5 : 0.14)),
                    lineWidth: waits || card.id == current ? 1.5 : 1
                )
            }
            .contentShape(shape)
        }
        .buttonStyle(RailButtonStyle(scale: 0.97))
        .overlay(alignment: .topTrailing) {
            Button { close(card.id) } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "Close \(card.title)"))
        }
        .contextMenu {
            Button("Rename", systemImage: "character.cursor.ibeam") { rename(card.id) }
                .menuInk()
            Button("Close", systemImage: "xmark", role: .destructive) { close(card.id) }
                .menuDanger()
        }
    }
}
