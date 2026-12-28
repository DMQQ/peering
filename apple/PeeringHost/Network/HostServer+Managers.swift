import Foundation
import RemoteCore

extension HostServer {
    /// The managers are handed what they call out through when they are made, so none of it is state a reader could find half set.
    static func makeTerminalManager(presence: PhonePresenceRegistry, callbacks: HostServerCallbacks) -> TerminalSessionManager {
        TerminalSessionManager(
            presence: { presence.presence(of: $0) },
            onPushNeeded: { token, title, message in callbacks.onPushNeeded?(token, title, message) }
        )
    }

    static func makeAgentManager(presence: PhonePresenceRegistry, callbacks: HostServerCallbacks) -> AgentSessionManager {
        AgentSessionManager(
            presence: { presence.presence(of: $0) },
            onPushNeeded: { token, title, message, action in callbacks.onAgentPushNeeded?(token, title, message, action) },
            onActivityChanged: { active in callbacks.onAgentActivity?(active) }
        )
    }

    /// What needs the server whole: the Live Activity publisher and the routine scheduler both hold the agent manager, so it cannot be made with them.
    func wireManagers() {
        agentManager.onChatStateChanged = { [weak self] clientID in
            self?.activityPublisher.changed(clientID: clientID)
        }
        let routines = routineScheduler
        // Weak: the scheduler holds the manager, and a strong capture here kept both, their timer and every running CLI alive after Stop.
        agentManager.routineRequests = { [weak routines] in routines?.handle(clientID: $0, request: $1, sink: $2) }
        routines.start()
    }
}
