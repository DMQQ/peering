import PeeringKit
import RemoteCore
import SwiftUI

extension AgentChatScreen {
    /// The hub's Chats list: stopped chats sit in History there, so they get no tab either. The open one always keeps its tab.
    var tabbedSessions: [RemoteAgentSession] {
        let open = model.agentSessions.filter { $0.id == currentID || !AgentPause.isPaused($0.transcript) }
        let byID = Dictionary(open.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return AgentTabOrder.applied(tabOrder, to: open.map(\.id)).compactMap { byID[$0] }
    }

    func beginRename(_ session: RemoteAgentSession) {
        renameText = session.title
        renamingID = session.id
    }
}

extension AgentChatScreen {
    /// A browser's tab button: the number of open chats in a rounded square, with a blue dot while one of the others needs an answer.
    var switcherButton: some View {
        let othersWait = tabbedSessions.contains { $0.id != currentID && $0.state == .awaitingApproval }
        return Button(action: openSwitcher) {
            Text("\(tabbedSessions.count)")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(ColorPalette.ink)
                .frame(width: 24, height: 24)
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(ColorPalette.ink.opacity(0.85), lineWidth: 1.5))
                .overlay(alignment: .topTrailing) {
                    if othersWait { Circle().fill(ColorPalette.accent).frame(width: 9, height: 9).offset(x: 4, y: -4) }
                }
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(Text("\(tabbedSessions.count) chats open"))
    }

    func setSwitcher(_ shown: Bool, fading: Bool = false) {
        fadesSwitcherOut = fading
        showsSwitcher = shown
    }

    func syncSwitcherWindow(_ shown: Bool) {
        if shown {
            AgentSwitcherWindow.shared.show { AnyView(switcher(opening: $0)) }
        } else {
            AgentSwitcherWindow.shared.hide(fading: fadesSwitcherOut)
        }
    }

    func openSwitcher() {
        guard tabbedSessions.count > 1 else { return }
        setSwitcher(true)
    }

    func switcher(opening picture: UIImage?) -> AgentChatSwitcher {
        let cards = Dictionary(model.agentCards.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return AgentChatSwitcher(
            entries: tabbedSessions.compactMap { session in cards[session.id].map { AgentChatSwitcher.Entry(card: $0, session: session) } },
            current: currentID,
            openingPicture: picture,
            select: { id in
                currentID = id
                setSwitcher(false, fading: true)
            },
            rename: { id in
                if let session = tabbedSessions.first(where: { $0.id == id }) {
                    setSwitcher(false)
                    beginRename(session)
                }
            },
            // The confirmation lives on this screen, beneath the grid's window, so the grid goes first.
            close: { id in
                setSwitcher(false)
                pendingClose = tabbedSessions.first { $0.id == id }
            },
            move: { order in
                tabOrder = order
                AgentTabOrderStore.save(order)
            },
            done: { setSwitcher(false, fading: true) }
        )
    }
}
