import Foundation
import RemoteCore

extension HostServer {
    func wireManagers() {
        terminalManager.onPushNeeded = { [weak self] token, title, message in
            self?.callbacks.onPushNeeded?(token, title, message)
        }
        agentManager.onPushNeeded = { [weak self] token, title, message, action in
            self?.callbacks.onAgentPushNeeded?(token, title, message, action)
        }
        agentManager.onActivityChanged = { [weak self] active in
            self?.callbacks.onAgentActivity?(active)
        }
        agentManager.onChatStateChanged = { [weak self] clientID in
            self?.activityPublisher.changed(clientID: clientID)
        }
        let presence = presence
        agentManager.presence = { presence.presence(of: $0) }
        terminalManager.presence = { presence.presence(of: $0) }
        let routines = routineScheduler
        // Weak: the scheduler holds the manager, and a strong capture here kept both, their timer and every running CLI alive after Stop.
        agentManager.routineRequests = { [weak routines] in routines?.handle(clientID: $0, request: $1, sink: $2) }
        routines.start()
    }
}
