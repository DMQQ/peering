import Foundation
import PeeringKit
import RemoteCore

/// What a phone asks of its chats, each request handed to the part that answers it.
extension AgentSessionManager {
    /// - Parameter connection: the connection the request came on, which `sink` answers through.
    func handle(clientID: String, connection: UUID, request: AgentRequest, sink: @escaping Sink) {
        guard !clientID.isEmpty else {
            sink(.failed(sessionID: nil, message: "The authenticated device has no identity."))
            return
        }
        lock.withLock { sinks.asked(connection, of: clientID, sink: sink) }

        switch AgentRequestRoute(request) {
        case .chats(let own): answer(own, clientID: clientID, sink: sink)
        case .away(let own): handleAway(own, clientID: clientID, sink: sink)
        case .routines(let own): routineRequests?(clientID, own, sink)
        }
    }

    private func answer(_ request: AgentRequestRoute.ChatRequest, clientID: String, sink: @escaping Sink) {
        /// Runs `body` with the client's chat, or tells the client the chat is gone.
        func withChat(_ id: UUID, _ body: (AgentSession) -> Void) {
            if let session = owned(id, by: clientID, reporting: sink) { body(session) }
        }

        switch request {
        case .list: listChats(of: clientID, sink: sink)
        case .history(let id, let since): withChat(id) { replay($0, since: since, sink: sink) }
        case .start(let agentID, let directory): start(agentID: agentID, requested: directory, clientID: clientID, sink: sink)
        case .prompt(let id, let text): withChat(id) { promptChat($0, with: text, sink: sink) }
        // Reported back through ``onModel`` by the adapter, and by the CLI's own answer where it gives one.
        case .setModel(let id, let model): withChat(id) { ensureLive($0)?.setModel(model) }
        case .setPermissionMode(let id, let mode): withChat(id) { setPermissionMode(mode, of: $0, sink: sink) }
        case .approval(let id, let approvalID, let decision):
            resolveApproval(approvalID, with: decision, inChat: id, clientID: clientID, sink: sink)
        case .interrupt(let id): interruptChat(id, clientID: clientID)
        case .close(let id): closeChat(id, clientID: clientID, sink: sink)
        case .browse(let path): AgentDirectoryBrowser.list(requested: path, sink: sink)
        case .changes(let id): withChat(id) { AgentChangesReader.read(directory: $0.directory, sessionID: id, sink: sink) }
        case .commit(let id, let paths, let message):
            withChat(id) { AgentGitActions.commit(directory: $0.directory, sessionID: id, paths: paths, message: message, sink: sink) }
        case .push(let id): withChat(id) { AgentGitActions.push(directory: $0.directory, sessionID: id, sink: sink) }
        case .github(let id): withChat(id) { AgentGitHubActions.read(directory: $0.directory, sessionID: id, sink: sink) }
        case .githubAction(let id, let action):
            withChat(id) { AgentGitHubActions.perform(action, directory: $0.directory, sessionID: id, sink: sink) }
        case .pause(let id): withChat(id) { pause($0, sink: sink) }
        case .queue(let id, let text): withChat(id) { handleQueue(text, for: $0, sink: sink) }
        case .unqueue(let id, let index, let text):
            if let session = owned(id, by: clientID) { handleUnqueue(text, at: index, for: session) }
        case .listResumable: listResumable(clientID: clientID, sink: sink)
        case .resume(let agentID, let cliSessionID): resume(agentID: agentID, cliSessionID: cliSessionID, clientID: clientID, sink: sink)
        case .peekResumable(let cliSessionID): peekResumable(cliSessionID: cliSessionID, sink: sink)
        }
    }

    private func listChats(of clientID: String, sink: Sink) {
        let snapshot = lock.withLock {
            sessions.values
                .filter { $0.ownerClientID == clientID }
                .map(\.info)
                .sorted { $0.createdAt < $1.createdAt }
        }
        sink(.snapshot(snapshot))
        announceQueues(ownedBy: clientID, to: sink)
    }

    private func promptChat(_ session: AgentSession, with text: String, sink: Sink) {
        guard text.utf8.count <= 64 * 1024 else {
            sink(.failed(sessionID: session.id, message: "That prompt is too long to send."))
            return
        }
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        if !sendNow(text, to: session) {
            sink(.failed(sessionID: session.id, message: "That chat cannot be continued. Start a new one."))
        }
    }

    private func setPermissionMode(_ mode: AgentPermissionMode, of session: AgentSession, sink: Sink) {
        guard adapter(of: session).permissionModes.contains(mode) else {
            sink(.failed(sessionID: session.id, message: "This agent cannot run in that mode."))
            return
        }
        // Reported through ``onPermissionMode`` once the CLI has taken it, as the model is.
        ensureLive(session)?.setPermissionMode(mode)
    }

    private func resolveApproval(
        _ approvalID: String, with decision: AgentApprovalDecision, inChat id: UUID, clientID: String, sink: Sink
    ) {
        // A hook in a terminal has no chat here to own it.
        if externalApprovals?(approvalID, decision) == true { return }
        guard let session = owned(id, by: clientID, reporting: sink) else { return }
        guard lock.withLock({ session.pendingApprovals.remove(approvalID) != nil }) else { return }
        append(.approvalResolved(approvalID: approvalID, decision: decision), to: session)
        adapter(of: session).respond(approvalID: approvalID, decision: decision)
    }

    private func interruptChat(_ id: UUID, clientID: String) {
        guard let session = owned(id, by: clientID) else { return }
        if lock.withLock({ session.adapterLive }) { adapter(of: session).interrupt() }
    }

    private func closeChat(_ id: UUID, clientID: String, sink: Sink) {
        guard let session = owned(id, by: clientID) else { return }
        remove(session)
        sink(.closed(sessionID: id))
    }

    private func owned(_ id: UUID, by clientID: String) -> AgentSession? {
        lock.withLock {
            guard let session = sessions[id], session.ownerClientID == clientID else { return nil }
            return session
        }
    }

    func owned(_ id: UUID, by clientID: String, reporting sink: Sink) -> AgentSession? {
        let session = owned(id, by: clientID)
        if session == nil { sink(.failed(sessionID: id, message: "That chat is no longer here.")) }
        return session
    }
}
