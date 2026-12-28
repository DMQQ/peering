import Foundation
import PeeringKit
import RemoteCore

extension MacSession {
    /// Every wire case is spelled out, so a new one does not compile until it is given a home.
    func apply(agent event: AgentEvent) {
        let event = HostWireText.localized(event)
        defer {
            if case .stream = event { scheduleAgentCards() } else { refreshAgentCards() }
        }
        // News of a chat this phone does not hold changes nothing, so nothing is published for it either.
        if let id = AgentRoster.chatRequired(by: event), !agentSessions.contains(where: { $0.id == id }) { return }
        switch event {
        case .snapshot(let infos): handle(agent: .listed(infos, typedNames: agentChatNames.names(of: infos.map(\.id))))
        case .created(let info): handle(agent: .created(info, typedName: agentChatNames.name(for: info.id)))
        case .stream(let id, let streamEvent): receiveAgentStream(streamEvent, in: id)
        case .replay(let id, let events, _, let truncatedAtFront): receiveAgentReplay(events, truncatedAtFront: truncatedAtFront, in: id)
        case .modelChanged(let id, let model): handle(agent: .modelChanged(id: id, model: model))
        case .usageChanged(let id, let usage): handle(agent: .usageChanged(id: id, usage: usage))
        case .permissionModeChanged(let id, let mode): handle(agent: .permissionModeChanged(id: id, mode: mode))
        case .queueChanged(let id, let prompts): handle(agent: .queueChanged(id: id, prompts: prompts))
        case .closed(let id): handle(agent: .closed(id: id))
        case .failed(let id, let message):
            Analytics.agentFailed(stage: id == nil ? .start : .stream)
            #if DEBUG
            if let id, AgentSeed.owns(id) { return }
            #endif
            handle(agent: .failed(id: id, message: message, routinesAwaiting: agentRoutinesAwaiting))
        case .directory(let path, let entries, _): agentPicker.show(entries, at: path)
        case .browseWaiting(_, let message): agentPicker.wait(saying: message)
        case .browseFailure(_, let message): agentPicker.fail(saying: message)
        case .changes(let id, let report): receiveAgentChanges(report, for: id)
        case .gitResult(let id, let result): receiveGitResult(result, for: id)
        case .github(let id, let report): agentGitHub[id] = report
        case .githubResult(let id, let result): receiveGitHubResult(result, for: id)
        case .resumable(let sessions): resumableSessions = sessions
        case .resumablePeek(let cliSessionID, let events): resumablePeeks[cliSessionID] = RemoteAgentSession.peek(of: events)
        case .routines(let routines): receiveAgentRoutines(routines)
        }
        publishWork()
        publishAgentWidget()
        publishWatchApprovals()
    }

    /// Applied in place and not through the roster: see ``AgentRoster``.
    private func receiveAgentStream(_ event: AgentStreamEvent, in id: UUID) {
        guard let index = agentSessions.firstIndex(where: { $0.id == id }) else { return }
        let news = agentSessions[index].receive(event)
        if let approvalID = news.resolvedApprovalID { resolvedApprovalIDs.insert(approvalID) }
        announceAgentChange(at: index, after: news)
        // Events on a chat never read are the tail of a conversation, not the conversation: it is loaded when its replay lands.
        if !agentSessions[index].isLoaded { ensureAgentHistory(id) }
    }

    private func receiveAgentReplay(_ events: [AgentStreamEvent], truncatedAtFront: Bool, in id: UUID) {
        guard let index = agentSessions.firstIndex(where: { $0.id == id }) else { return }
        agentSessions[index].receive(replay: events, truncatedAtFront: truncatedAtFront)
        agentHistoryRequests.markAnswered(id)
    }

    private func receiveAgentChanges(_ report: AgentChangesReport, for id: UUID) {
        agentChanges[id] = report
        agentChangesLoading.remove(id)
    }

    private func receiveGitResult(_ result: AgentGitResult, for id: UUID) {
        if !result.succeeded {
            Analytics.agentFailed(stage: PhoneFailure.AgentStage(operation: result.operation))
        }
        agentGitBusy[id] = nil
        agentGitResults[id] = result
    }

    private func receiveGitHubResult(_ result: AgentGitHubResult, for id: UUID) {
        agentGitHubBusy[id] = nil
        agentGitHubResults[id] = result
    }

    private func receiveAgentRoutines(_ routines: [AgentRoutine]) {
        agentRoutines = routines
        RoutineWidgetPublisher.publish(routines)
        agentRoutinesAwaiting = false
    }
}
