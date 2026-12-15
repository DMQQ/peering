import PeeringKit
import RemoteCore
import SwiftUI

/// The open chats as cards. A card zooms open into its chat, can be dragged into a new place, and keeps the long-press menu the rows had.
struct HubChatGrid: View {
    @Environment(SessionModel.self) private var model

    let open: (AgentCardDigest) -> Void
    let newChat: (AgentCardDigest) -> Void
    let rename: (AgentCardDigest) -> Void
    let close: (AgentCardDigest) -> Void

    @State private var tabOrder = AgentTabOrderStore.load()
    @State private var dropTarget: UUID?

    private var cards: [AgentCardDigest] {
        let active = model.agentCards.filter { !$0.isPaused }
        let byID = Dictionary(active.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return AgentTabOrder.applied(tabOrder, to: active.map(\.id)).compactMap { byID[$0] }
    }

    var body: some View {
        LazyVGrid(columns: hubTileColumns, spacing: 12) {
            ForEach(cards) { card in tile(card) }
        }
    }

    private func tile(_ card: AgentCardDigest) -> some View {
        let session = model.agentSessions.first { $0.id == card.id }
        return Button { open(card) } label: {
            HubTile(id: card.id, title: card.title, waitsOnYou: card.state == .awaitingApproval, isTargeted: dropTarget == card.id) {
                if let session, !session.transcript.isEmpty {
                    // The transcript paints the page's own colour, so the card's tone goes over it.
                    AgentChatMiniature(session: session)
                        .overlay((card.state == .awaitingApproval ? ColorPalette.accent.opacity(0.2) : Color.white.opacity(0.07)).allowsHitTesting(false))
                } else {
                    HubChatDigestFace(card: card)
                }
            } mark: {
                AgentSessionStateMark(state: card.state)
            }
        }
        .buttonStyle(RailButtonStyle(scale: 0.97))
        .draggable(card.id.uuidString) {
            HubChatDigestFace(card: card).frame(width: 150, height: 200).clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .dropDestination(for: String.self) { items, _ in
            guard let moved = items.first.flatMap(UUID.init(uuidString:)) else { return false }
            withAnimation(.spring(duration: 0.32, bounce: 0)) {
                tabOrder = AgentTabOrder.moving(moved, onto: card.id, in: cards.map(\.id))
            }
            AgentTabOrderStore.save(tabOrder)
            return true
        } isTargeted: { dropTarget = $0 ? card.id : nil }
        .contextMenu {
            Button("New chat here", systemImage: "plus.bubble") { newChat(card) }
                .menuInk()
            Button("Rename", systemImage: "character.cursor.ibeam") { rename(card) }
                .menuInk()
            Button("Close", systemImage: "xmark", role: .destructive) { close(card) }
                .menuDanger()
        }
        .accessibilityIdentifier("chat-row")
    }
}
