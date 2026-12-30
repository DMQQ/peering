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

    /// Made in the initialiser and never lazily: it is reached from the main actor, the server's queue and the agent manager's callbacks, and a lazy property made on first use could be made twice.
    static func makeActivityPublisher(
        hostID: String, presence: PhonePresenceRegistry, agentManager: AgentSessionManager, callbacks: HostServerCallbacks
    ) -> HostLiveActivityPublisher {
        HostLiveActivityPublisher(
            hostID: hostID,
            presence: { presence.presence(of: $0) },
            observedChats: { agentManager.liveActivityObservations(for: $0) },
            decisionsOnly: { AgentAlertPreferences.shared.decisionsOnly(for: $0) },
            send: { push, done in
                guard let send = callbacks.onActivityPush else { return done() }
                send(push, done)
            }
        )
    }

    /// Ends and deletes what an unpaired phone left running here, or every phone: nobody could see it or stop it any more. After its sessions are cancelled, on the server queue.
    func deleteWork(ownedBy clientID: String?) {
        // Routines first, so none starts a chat behind the deletion.
        routineScheduler.deleteRoutines(ownedBy: clientID) { [agentManager] in agentManager.deleteChats(ownedBy: clientID) }
        terminalManager.closeShells(ownedBy: clientID)
        if let clientID { activityPublisher.forget(clientID: clientID) }
    }

    /// What the agent manager is told only once the publisher and the scheduler exist: both hold it, so it cannot be made with them.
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
