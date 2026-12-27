import Foundation
import PeeringKit
import RemoteCore

extension MacSession {
    var agentChatNames: AgentChatNames { AgentChatNames(hostKey: hostID) }

    /// Every chat built from the Mac's listing comes through here: built straight from the listing, it shows the Mac's title over a name typed on this phone.
    func agentSession(from info: AgentSessionInfo) -> RemoteAgentSession {
        var session = RemoteAgentSession(info)
        session.title = agentChatNames.title(for: info.id, macTitle: info.title)
        return session
    }

    func renameAgentChat(_ id: UUID, to name: String) {
        guard let index = agentSessions.firstIndex(where: { $0.id == id }) else { return }
        let names = agentChatNames
        let hadName = names.name(for: id) != nil
        names.setName(name, for: id)
        if let kept = names.name(for: id) {
            agentSessions[index].title = kept
        } else if hadName {
            // The Mac's own title was covered by the name just taken away, so the listing is asked for again.
            refreshAgentSessions()
        }
        refreshAgentCards()
        publishWork()
        publishAgentWidget()
        publishWatchApprovals()
    }
}
