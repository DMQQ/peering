import PeeringKit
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
            .pageToolbarBackground()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done", action: done) }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func tile(_ card: AgentCardDigest) -> some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        let waits = card.state == .awaitingApproval
        let isCurrent = card.id == current
        return Button { select(card.id) } label: {
            VStack(alignment: .leading, spacing: 10) {
                header(card)
                page(card)
                footer(card, waits: waits)
            }
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 190, alignment: .topLeading)
            .background {
                ZStack {
                    Color.black.opacity(0.35)
                    LinearGradient(
                        colors: [ColorPalette.accent.opacity(waits ? 0.34 : isCurrent ? 0.2 : 0.07), .clear],
                        startPoint: .top, endPoint: .center
                    )
                }
                .clipShape(shape)
            }
            .overlay {
                shape.strokeBorder(
                    waits || isCurrent ? AnyShapeStyle(ColorPalette.accent.opacity(waits ? 1 : 0.6)) : AnyShapeStyle(.white.opacity(0.14)),
                    lineWidth: waits || isCurrent ? 1.5 : 1
                )
            }
            .contentShape(shape)
        }
        .buttonStyle(RailButtonStyle(scale: 0.97))
        .overlay(alignment: .topTrailing) { closeButton(card) }
        .contextMenu {
            Button("Rename", systemImage: "character.cursor.ibeam") { rename(card.id) }
                .menuInk()
            Button("Close", systemImage: "xmark", role: .destructive) { close(card.id) }
                .menuDanger()
        }
    }

    private func header(_ card: AgentCardDigest) -> some View {
        HStack(spacing: 8) {
            AgentSessionStateMark(state: card.state)
                .frame(width: 26, height: 26)
                .background(.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            Text(card.title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(ColorPalette.ink)
                .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.trailing, 30)
    }

    /// A small snapshot of the page, as a browser tab shows: the last thing the chat said, set small and fading out at the bottom.
    private func page(_ card: AgentCardDigest) -> some View {
        Text(card.preview ?? card.activity ?? "")
            .font(.system(size: 11, design: .monospaced))
            .foregroundStyle(.white.opacity(0.62))
            .lineSpacing(2)
            .lineLimit(7)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(8)
            .background(.black.opacity(0.28), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .mask(LinearGradient(stops: [.init(color: .black, location: 0.6), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
    }

    private func footer(_ card: AgentCardDigest, waits: Bool) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "folder.fill")
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
            Text((card.directory as NSString).lastPathComponent)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Spacer(minLength: 0)
            if waits {
                Image(systemName: "hand.raised.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(ColorPalette.accent)
                    .accessibilityLabel(Text("Waiting on you"))
            } else if let plan = card.plan, plan.total > 0 {
                Text(verbatim: "\(plan.completed)/\(plan.total)")
                    .font(.system(size: 11, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func closeButton(_ card: AgentCardDigest) -> some View {
        Button { close(card.id) } label: {
            Image(systemName: "xmark")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.white.opacity(0.7))
                .frame(width: 22, height: 22)
                .background(.white.opacity(0.1), in: Circle())
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: "Close \(card.title)"))
    }
}
