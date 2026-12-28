import Foundation
import PeeringKit
import RemoteCore

/// The one place a chat event's effects are performed. ``AgentRoster`` decides what an event changes and what follows from it; this writes the change back and does what follows.
extension MacSession {
    var agentRoster: AgentRoster {
        AgentRoster(
            sessions: agentSessions, selectedID: selectedAgentSessionID, newID: newAgentSessionID,
            hasListing: hasAgentListing, queues: hostAgentQueues, historyRequests: agentHistoryRequests
        )
    }

    func handle(agent event: AgentRoster.Event) {
        var roster = agentRoster
        let effects = roster.handle(event)
        adopt(roster)
        perform(agent: effects)
    }

    /// Before any effect is performed: asking for a conversation looks its chat up in the list and in the asks already made.
    private func adopt(_ roster: AgentRoster) {
        agentSessions = roster.sessions
        if roster.selectedID != selectedAgentSessionID { selectedAgentSessionID = roster.selectedID }
        if roster.newID != newAgentSessionID { newAgentSessionID = roster.newID }
        if roster.hasListing != hasAgentListing { hasAgentListing = roster.hasListing }
        if roster.queues != hostAgentQueues { hostAgentQueues = roster.queues }
        if roster.historyRequests != agentHistoryRequests { agentHistoryRequests = roster.historyRequests }
    }

    private func perform(agent effects: [AgentRoster.Effect]) {
        for effect in effects {
            switch effect {
            case .keepNames(let ids): agentChatNames.keep(only: ids)
            case .loadHistory(let id, let since): loadAgentHistory(id, since: since)
            case .ensureHistory(let id): ensureAgentHistory(id)
            case .sendAwayControls(let ids): sendAwayControls(for: ids)
            case .warnNearLimit(let usage, let id): warnIfNearFiveHourLimit(usage, inChat: id)
            case .forgetChat(let id): forgetAgentChat(id)
            case .clearPendingChangesWork(let id, let message): clearPendingChangesWork(of: id, because: message)
            case .failRoutines(let message): failAgentRoutines(saying: message)
            case .note(let message): append(note: message)
            }
        }
    }

    private func warnIfNearFiveHourLimit(_ usage: AgentUsage, inChat id: UUID) {
        guard let session = agentSessions.first(where: { $0.id == id }) else { return }
        warnIfNearFiveHourLimit(usage, in: session)
    }

    /// Answered: left set, every later failure with no chat to name was filed as the routines' too.
    private func failAgentRoutines(saying message: String) {
        agentRoutinesAwaiting = false
        agentRoutineFailure = message
    }
}
