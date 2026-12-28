import Foundation
import RemoteCore

@testable import PeeringKit

/// What `MacSession` holds of one Mac's shells and chats, moved by a wire's events as `MacSession.apply(terminal:)` and `apply(agent:)` move them. An ask for a conversation goes back over the wire; every effect is kept to be read.
final class PhoneRosters: @unchecked Sendable {
    struct State {
        var shells = TerminalRoster()
        var chats = AgentRoster()
        var shellEffects: [TerminalRoster.Effect] = []
        var chatEffects: [AgentRoster.Effect] = []
    }

    /// Guards `state` and `wire`.
    private let lock = NSLock()
    private var state = State()
    private weak var wire: ClientSession?

    func attach(_ wire: ClientSession) {
        lock.withLock { self.wire = wire }
    }

    func read<T>(_ body: (State) -> T) -> T {
        lock.withLock { body(state) }
    }

    func apply(_ event: ClientSession.Event) {
        let (asks, wire) = lock.withLock { () -> ([AgentRequest], ClientSession?) in
            switch event {
            case .terminal(let event):
                state.apply(terminal: event)
                return ([], nil)
            case .agent(let event):
                return (state.apply(agent: event), self.wire)
            default:
                return ([], nil)
            }
        }
        for ask in asks { wire?.sendAgent(ask) }
    }
}

extension PhoneRosters.State {
    fileprivate mutating func apply(terminal event: TerminalEvent) {
        switch event {
        case .snapshot(let infos): shellEffects += shells.handle(.listed(infos))
        case .created(let info): shellEffects += shells.handle(.created(info))
        case .closed(let id): shellEffects += shells.handle(.closed(id: id))
        case .output(let id, let data):
            if let index = shells.terminals.firstIndex(where: { $0.id == id }) { shells.terminals[index].receive(data) }
        default: break
        }
    }

    /// - Returns: what to ask the Mac for.
    fileprivate mutating func apply(agent event: AgentEvent) -> [AgentRequest] {
        if let id = AgentRoster.chatRequired(by: event), !chats.sessions.contains(where: { $0.id == id }) { return [] }
        var effects: [AgentRoster.Effect] = []
        switch event {
        case .snapshot(let infos): effects = chats.handle(.listed(infos, typedNames: [:]))
        case .created(let info): effects = chats.handle(.created(info, typedName: nil))
        case .closed(let id): effects = chats.handle(.closed(id: id))
        case .replay(let id, let events, _, let truncatedAtFront):
            if let index = chats.sessions.firstIndex(where: { $0.id == id }) {
                chats.sessions[index].receive(replay: events, truncatedAtFront: truncatedAtFront)
                chats.historyRequests.markAnswered(id)
            }
        default: break
        }
        chatEffects += effects
        return effects.compactMap { ask(for: $0) }
    }

    private mutating func ask(for effect: AgentRoster.Effect) -> AgentRequest? {
        switch effect {
        case .loadHistory(let id, let since):
            return .history(sessionID: id, since: since)
        case .ensureHistory(let id):
            guard let chat = chats.sessions.first(where: { $0.id == id }),
                  chats.historyRequests.claim(id, isLoaded: chat.isLoaded, wireIsUp: true)
            else { return nil }
            return .history(sessionID: id, since: 0)
        default:
            return nil
        }
    }
}
