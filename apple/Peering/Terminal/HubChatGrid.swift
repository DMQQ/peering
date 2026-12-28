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

    private func face(_ card: AgentCardDigest, targeted: Bool) -> some View {
        HubTile(id: card.id, title: card.title, waitsOnYou: card.state == .awaitingApproval, isTargeted: targeted) {
            faceContent(card)
        } mark: {
            AgentSessionStateMark(state: card.state)
        }
    }

    private func faceContent(_ card: AgentCardDigest) -> some View {
        WindowFrame(cornerRadius: 22, barHeight: 28) {
            // From the card, not `model.agentSessions`: reading that array here redrew every card on every token of any chat.
            if card.recent.isEmpty {
                HubChatDigestFace(card: card)
            } else {
                AgentChatMiniature(items: card.recent, isWorking: card.state == .working)
                    .padding([.horizontal, .bottom], 8)
            }
        }
    }

    /// What follows the finger. The tile's glass does not render in a drag's snapshot, which left a clear rectangle with a title, so the card is drawn solid.
    private func dragPreview(_ card: AgentCardDigest) -> some View {
        VStack(spacing: 8) {
            faceContent(card)
                .frame(width: 170, height: 230)
                .background(Color(white: 0.16))
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            Text(verbatim: card.title)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
        }
        .frame(width: 170)
    }

    private func tile(_ card: AgentCardDigest) -> some View {
        Button { open(card) } label: { face(card, targeted: dropTarget == card.id) }
        .buttonStyle(RailButtonStyle(scale: 0.97))
        // One element named after the chat, where the miniature's lines were read out as the card's name. A representation, because `accessibilityElement(children: .ignore)` and hiding the face both left those lines in the tree.
        .accessibilityRepresentation {
            Button { open(card) } label: { Text(verbatim: card.title) }
                .accessibilityValue(stateName(card.state))
        }
        .accessibilityIdentifier("chat-row")
        .draggable(card.id.uuidString) { dragPreview(card) }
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
            Button("End", systemImage: "xmark", role: .destructive) { close(card) }
                .menuDanger()
        }
    }

    private func stateName(_ state: AgentSessionState) -> String {
        switch state {
        case .working: String(localized: "Working")
        case .awaitingApproval: String(localized: "Waiting on you")
        case .failed: String(localized: "Failed")
        case .idle: String(localized: "Idle")
        case .exited: String(localized: "Ended")
        }
    }
}
