import Foundation
import PeeringKit
import RemoteCore

extension MacSession {
    /// ``AgentRoster/step(for:typedNames:routinesAwaiting:)`` says which events are the chats'; the rest go to ``apply(agentAside:)``.
    func apply(agent event: AgentEvent) {
        let event = HostWireText.localized(event)
        defer {
            if case .stream = event { scheduleAgentCards() } else { refreshAgentCards() }
        }
        // News of a chat this phone does not hold changes nothing, so nothing is published for it either.
        if let id = AgentRoster.chatRequired(by: event), !agentSessions.contains(where: { $0.id == id }) { return }
        if case .failed(let id, _) = event {
            Analytics.agentFailed(stage: id == nil ? .start : .stream)
            #if DEBUG
            if let id, AgentSeed.owns(id) { return }
            #endif
        }
        switch AgentRoster.step(for: event, typedNames: agentChatNames, routinesAwaiting: agentRoutinesAwaiting) {
        case .move(let rosterEvent): handle(agent: rosterEvent)
        case .stream(let id, let streamEvent): receiveAgentStream(streamEvent, in: id)
        case .replay(let id, let events, let truncatedAtFront): receiveAgentReplay(events, truncatedAtFront: truncatedAtFront, in: id)
        case nil: apply(agentAside: event)
        }
        publishWork()
        publishAgentWidget()
        publishWatchApprovals()
    }

    /// What the Mac says that is not about a chat in the list. Every wire case is spelled out, so a new one does not compile until it is given a home here or in ``AgentRoster``.
    private func apply(agentAside event: AgentEvent) {
        switch event {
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
        case .snapshot, .created, .stream, .replay, .modelChanged, .usageChanged, .permissionModeChanged, .queueChanged,
             .closed, .failed:
            break
        }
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
