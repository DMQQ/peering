import Foundation
import os
import PeeringKit
import RemoteCore

/// Starting, restarting, ending and observing a session's CLI.
extension AgentSessionManager {
    /// The adapter to talk to: a chat whose CLI is not running gets a new one that resumes where it left off.
    /// Nil for a chat that cannot be continued or is no longer held. See ``AgentChatRevival``.
    func ensureLive(_ session: AgentSession) -> (any AgentAdapter)? {
        let (standing, live, resume) = lock.withLock { (revivalLocked(of: session), session.adapter, session.resume) }
        switch standing {
        case .useLive: return live
        case .nothing: return nil
        case .start: break
        }
        guard let entry = AgentCatalogue.entry(for: session.agentID) else { return nil }
        // Made outside the lock, so two callers can each make one and a close can land meanwhile. Asked again before it is put in: the second caller uses the first's, a chat closed since gets none, and an adapter not put in was never started.
        let made = entry.make(URL(fileURLWithPath: session.directory), resume)
        let (decision, adapter): (AgentChatRevival, any AgentAdapter) = lock.withLock {
            let decision = revivalLocked(of: session)
            guard decision == .start else { return (decision, session.adapter) }
            session.adapter = made
            session.adapterLive = true
            if session.state == .exited || session.state == .failed { session.state = .idle }
            return (.start, made)
        }
        switch decision {
        case .useLive: return adapter
        case .nothing: return nil
        case .start: break
        }
        attach(adapter, to: session)
        launch(adapter, for: session)
        agentLog.notice("agent chat restarted · \(session.agentID, privacy: .public)")
        return adapter
    }

    /// Called with the lock held.
    private func revivalLocked(of session: AgentSession) -> AgentChatRevival {
        AgentChatRevival.decide(
            isHeld: sessions[session.id] === session,
            adapterLive: session.adapterLive,
            namedByCLI: session.cliSessionID != nil,
            hasHistory: session.hasHistory
        )
    }

    func adapter(of session: AgentSession) -> any AgentAdapter {
        lock.withLock { session.adapter }
    }

    func attach(_ adapter: any AgentAdapter, to session: AgentSession) {
        adapter.onEvent = { [weak self, weak session] payload in
            guard let self, let session else { return }
            self.append(payload, to: session)
        }
        adapter.onUsage = { [weak self, weak session] usage in
            guard let self, let session else { return }
            self.change(session, \.usage, to: usage, announcing: .usageChanged(sessionID: session.id, usage: usage))
        }
        adapter.onPermissionMode = { [weak self, weak session] mode in
            guard let self, let session else { return }
            self.lock.withLock {
                if mode == .plan, session.permissionMode != .plan { session.modeBeforePlan = session.permissionMode }
            }
            self.change(session, \.permissionMode, to: mode, announcing: .permissionModeChanged(sessionID: session.id, mode: mode))
        }
        adapter.onModel = { [weak self, weak session] model in
            guard let self, let session else { return }
            // Sent, not appended: the model is a session fact, not transcript, so it is neither indexed nor replayed.
            self.change(session, \.model, to: model, announcing: .modelChanged(sessionID: session.id, model: model))
        }
    }

    /// Sets a session fact, and tells the owner and the disk only if it differs from what was held.
    func change<Value: Equatable>(
        _ session: AgentSession,
        _ path: ReferenceWritableKeyPath<AgentSession, Value>,
        to value: Value,
        announcing event: AgentEvent
    ) {
        let (changed, sink): (Bool, Sink?) = lock.withLock {
            guard session[keyPath: path] != value else { return (false, nil) }
            session[keyPath: path] = value
            return (true, sinks.sink(for: session.ownerClientID))
        }
        guard changed else { return }
        sink?(event)
        persist(session)
    }

    /// Off the connection's queue: resolving the binary runs a login shell and that queue carries pings.
    /// `started` runs once the CLI is up, and not at all when it could not be started.
    func launch(_ adapter: any AgentAdapter, for session: AgentSession, started: (@Sendable () -> Void)? = nil) {
        DispatchQueue.global(qos: .userInitiated).async { [weak self, weak session] in
            let directory = session.map { URL(fileURLWithPath: $0.directory) }
            if let directory, FolderAccessWatch.isMissing(directory.path) {
                self?.abandon(adapter, of: session, message: "There is no folder at \(directory.path) on this Mac.")
                return
            }
            if let directory {
                // The CLI's first read of a protected folder would park on the Mac's permission dialog with the chat looking busy, so the dialog is raised and explained here.
                let watched = session
                let readable = FolderAccessWatch.perform(
                    slow: { [weak self] in
                        guard let self, let watched else { return }
                        self.append(.notice(text: FolderAccessWatch.chatMessage), to: watched)
                    },
                    work: { FolderAccessWatch.requestAccess(to: directory.path) }
                )
                if !readable, let session {
                    self?.append(.notice(text: FolderAccessWatch.deniedMessage), to: session)
                }
            }
            do {
                try adapter.start()
                started?()
            } catch let failure as AgentLaunchFailure {
                agentLog.error("agent chat could not start · \(failure.message, privacy: .public)")
                self?.abandon(adapter, of: session, message: failure.message)
            } catch {
                Analytics.failed(error, in: .agent)
                agentLog.error("agent chat could not start · \(String(describing: error), privacy: .public)")
                self?.abandon(adapter, of: session, message: "That agent could not be started.")
            }
        }
    }

    /// A start that failed leaves the chat not live, so sending to it tries again.
    func abandon(_ adapter: any AgentAdapter, of session: AgentSession?, message: String) {
        guard let session else { return }
        lock.withLock { if session.adapter === adapter { session.adapterLive = false } }
        append(.failure(message: message), to: session)
    }

    /// Stops the process and keeps the chat. The adapter's callbacks are dropped first: its exit would otherwise be written into the transcript as the chat ending.
    func pause(_ session: AgentSession, sink: Sink) {
        enum Outcome { case paused(any AgentAdapter), withoutProcess, busy, nothingToPause }
        let outcome: Outcome = lock.withLock {
            guard !session.isBusy else { return .busy }
            // A chat that has talked but never named its session would start again with no memory of it.
            guard session.cliSessionID != nil || !session.hasHistory else { return .nothingToPause }
            // One read back from disk or continued from a terminal has no process to stop, and still belongs under history when asked.
            guard session.adapterLive else { return isPaused(session.transcript) ? .nothingToPause : .withoutProcess }
            session.adapterLive = false
            return .paused(session.adapter)
        }
        switch outcome {
        case .nothingToPause:
            return
        case .withoutProcess:
            append(.notice(text: AgentPause.notice), to: session)
            persist(session)
            refreshActivity()
        case .busy:
            sink(.failed(sessionID: session.id, message: "Stop the turn before moving this chat to history."))
        case .paused(let adapter):
            adapter.onEvent = nil
            adapter.onUsage = nil
            adapter.onPermissionMode = nil
            adapter.onModel = nil
            adapter.stop()
            append(.notice(text: AgentPause.notice), to: session)
            persist(session)
            refreshActivity()
            agentLog.notice("agent chat paused · \(session.agentID, privacy: .public)")
        }
    }

    private func isPaused(_ transcript: AgentTranscriptBuffer) -> Bool {
        if case .notice(let text)? = transcript.events.last?.payload { return text == AgentPause.notice }
        return false
    }

    /// Out of the table before its CLI is stopped. Stopped first, a message the ending turn released, or a prompt from another connection, started a CLI for a chat that was then removed, and nobody was left to stop it.
    func remove(_ session: AgentSession) {
        let taken: (any AgentAdapter)? = lock.withLock {
            guard sessions[session.id] === session else { return nil }
            sessions[session.id] = nil
            session.adapterLive = false
            // What waited behind the turn goes with the chat: left in place, the turn the stop ends would release the next one to a chat that is gone.
            session.queue = AgentPromptQueue()
            if let id = session.cliSessionID { releasedConversations.released(id, at: Date()) }
            return session.adapter
        }
        guard let taken else { return }
        taken.stop()
        forget(session.id)
        refreshActivity()
    }

    /// Stops and deletes one phone's chats, archived ones included, or every phone's. The CLI's own session files stay.
    func deleteChats(ownedBy clientID: String?) {
        let owned = lock.withLock { sessions.values.filter { clientID == nil || $0.ownerClientID == clientID } }
        for session in owned { remove(session) }
        persistQueue.async { [store] in store.removeAll(ownedBy: clientID) }
    }

    /// Through the queue the saves use, so a save already waiting cannot bring the file back.
    func forget(_ id: UUID) {
        persistQueue.async { [store] in store.remove(id) }
    }

    func refreshActivity() {
        if let changed = lock.withLock({ activityChangeLocked() }) { onActivityChanged(changed) }
    }

    /// Whether any chat is busy, when that differs from what was last reported. Called with the lock held.
    func activityChangeLocked() -> Bool? {
        let nowActive = sessions.values.contains { $0.isBusy }
        guard nowActive != wasActive else { return nil }
        wasActive = nowActive
        return nowActive
    }
}
