import PeeringKit
import RemoteCore
import SwiftUI

/// Every open chat as a card, the way a browser lays out its tabs. A card opens its chat with the system zoom, and going back from the chat shrinks it into its card. Cards can be dragged into a new order. A chat that needs an answer is outlined in the state blue.
struct AgentChatsScreen: View {
    @Environment(SessionModel.self) private var model

    let open: (UUID) -> Void

    @State private var tabOrder = AgentTabOrderStore.load()
    @State private var dropTarget: UUID?
    @State private var pendingClose: RemoteAgentSession?
    @State private var renaming: RemoteAgentSession?
    @State private var renameText = ""

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
    private static let tileHeight: CGFloat = 250

    /// The hub's Chats list: stopped chats sit in History there, so they get no card either.
    static func openSessions(in model: SessionModel, order: [UUID]) -> [RemoteAgentSession] {
        let open = model.agentSessions.filter { !AgentPause.isPaused($0.transcript) }
        let byID = Dictionary(open.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return AgentTabOrder.applied(order, to: open.map(\.id)).compactMap { byID[$0] }
    }

    private var sessions: [RemoteAgentSession] { Self.openSessions(in: model, order: tabOrder) }

    var body: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(sessions) { session in tile(session) }
            }
            .padding(16)
        }
        .background(ColorPalette.backdrop)
        .navigationTitle("Chats")
        .navigationBarTitleDisplayMode(.large)
        .toolbarBackground(ColorPalette.backdrop, for: .navigationBar)
        .alert("Rename", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Name", text: $renameText)
            Button("Cancel", role: .cancel) { renaming = nil }
            Button("Save") {
                if let renaming { model.renameAgentSession(renaming.id, to: renameText.trimmingCharacters(in: .whitespacesAndNewlines)) }
                renaming = nil
            }
        }
        .terminalEndPrompt(
            name: pendingClose?.title ?? "",
            detail: String(localized: "The agent stops working on your Mac. The Mac and the rest of the chats are left alone."),
            isPresented: Binding(get: { pendingClose != nil }, set: { if !$0 { pendingClose = nil } }),
            onEnd: {
                if let pendingClose { model.endAgentSession(pendingClose.id) }
                pendingClose = nil
            }
        )
    }

    private func tile(_ session: RemoteAgentSession) -> some View {
        let waits = session.state == .awaitingApproval
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return Button { open(session.id) } label: {
            AgentChatMiniature(session: session)
                .frame(maxWidth: .infinity)
                .frame(height: Self.tileHeight)
                .overlay(alignment: .bottom) { footer(session, waits: waits) }
                .clipShape(shape)
                .overlay {
                    shape.strokeBorder(waits ? AnyShapeStyle(ColorPalette.accent) : AnyShapeStyle(.white.opacity(0.14)), lineWidth: waits ? 1.5 : 1)
                }
                .overlay { if dropTarget == session.id { shape.fill(.white.opacity(0.08)) } }
                .contentShape(shape)
        }
        .buttonStyle(RailButtonStyle(scale: 0.97))
        .chatZoomSource(id: session.id)
        .overlay(alignment: .topTrailing) { closeButton(session) }
        .draggable(session.id.uuidString) {
            AgentChatMiniature(session: session)
                .frame(width: 150, height: 200)
                .clipShape(shape)
        }
        .dropDestination(for: String.self) { items, _ in
            guard let moved = items.first.flatMap(UUID.init(uuidString:)) else { return false }
            withAnimation(.spring(duration: 0.32, bounce: 0)) {
                tabOrder = AgentTabOrder.moving(moved, onto: session.id, in: sessions.map(\.id))
            }
            AgentTabOrderStore.save(tabOrder)
            return true
        } isTargeted: { dropTarget = $0 ? session.id : nil }
        .contextMenu {
            Button("Rename", systemImage: "character.cursor.ibeam") {
                renameText = session.title
                renaming = session
            }
            .menuInk()
            Button("Close", systemImage: "xmark", role: .destructive) { pendingClose = session }
                .menuDanger()
        }
    }

    private func footer(_ session: RemoteAgentSession, waits: Bool) -> some View {
        HStack(spacing: 6) {
            AgentSessionStateMark(state: session.state)
                .frame(width: 18, height: 18)
            Text(session.title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(ColorPalette.ink)
                .lineLimit(1)
            Spacer(minLength: 0)
            if waits {
                Image(systemName: "hand.raised.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(ColorPalette.accent)
                    .accessibilityLabel(Text("Waiting on you"))
            }
        }
        .padding(.horizontal, 10)
        .padding(.top, 22)
        .padding(.bottom, 9)
        .background(LinearGradient(colors: [.clear, .black.opacity(0.9)], startPoint: .top, endPoint: .bottom))
    }

    private func closeButton(_ session: RemoteAgentSession) -> some View {
        Button { pendingClose = session } label: {
            Image(systemName: "xmark")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.white.opacity(0.7))
                .frame(width: 22, height: 22)
                .background(.black.opacity(0.45), in: Circle())
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: "Close \(session.title)"))
    }
}
