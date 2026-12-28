import Foundation
import RemoteCore

@testable import PeeringKit

/// What `MacSession` holds of one Mac's shells and chats, moved by a wire's events through the steps `MacSession.apply(terminal:)` and `apply(agent:)` take. An ask for a conversation goes back over the wire; every effect is kept to be read.
final class PhoneRosters: @unchecked Sendable {
    struct State {
        var shells = TerminalRoster()
        var chats = AgentRoster()
        var shellEffects: [TerminalRoster.Effect] = []
        var chatEffects: [AgentRoster.Effect] = []
        let browserID = UUID()
        let typedNames: AgentChatNames
    }

    /// Guards `state` and `wire`.
    private let lock = NSLock()
    private var state: State
    private weak var wire: ClientSession?
    private let temporary = TemporaryDefaults()

    init() {
        state = State(typedNames: AgentChatNames(defaults: temporary.make(), hostKey: "paired-mac"))
    }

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
        guard let step = TerminalRoster.step(for: event, browserID: browserID, exitFailure: { "Exited with status \($0)" }) else { return }
        shellEffects += shells.take(step)
    }

    /// - Returns: what to ask the Mac for.
    fileprivate mutating func apply(agent event: AgentEvent) -> [AgentRequest] {
        guard let step = AgentRoster.step(for: event, typedNames: typedNames, routinesAwaiting: false) else { return [] }
        let effects = chats.take(step)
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
