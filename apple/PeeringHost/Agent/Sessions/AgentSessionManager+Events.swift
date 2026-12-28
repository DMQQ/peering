import Foundation
import PeeringKit
import os
import RemoteCore

/// Applying one adapter event to its session, and what follows from it: the owner's stream, a push, telemetry, the disk.
extension AgentSessionManager {
    /// What one event did to a session, worked out under the lock and acted on after it.
    struct Applied {
        var event: AgentStreamEvent
        var sink: Sink?
        var push: (title: String, body: String, action: RelayPushAction?)?
        var correctedModel: String?
        var emission: AgentTurnTelemetry.Emission?
        var activityChanged: Bool?
        var stateChanged = false
        var persists = false
        /// The next queued message, taken off the queue when the turn ended, to be sent as soon as the lock is let go.
        var releasedPrompt: String?
        var queueChanged = false
        /// How many waiting messages the chat's end discarded, so the transcript can say they never went.
        var droppedPrompts = 0
        /// The mode a plan approval lent for the turn, to be put back now the turn is over.
        var restoredMode: AgentPermissionMode?
        /// The mode put back on a chat whose process has gone, for the owner to show.
        var announcedMode: AgentPermissionMode?
    }

    func append(_ payload: AgentStreamEvent.Payload, to session: AgentSession) {
        // Read before the lock: one lock order everywhere avoids deadlock with the token store.
        let phone = presence?(session.ownerClientID) ?? .gone
        let token = Self.mayPush(payload) ? PushTokenStore.shared.pushableToken(for: session.ownerClientID, presence: phone) : nil
        let decisionsOnly = Self.mayPush(payload) && AgentAlertPreferences.shared.decisionsOnly(for: session.ownerClientID)
        let applied = lock.withLock {
            apply(payload, to: session, push: PushContext(token: token, presence: phone, decisionsOnly: decisionsOnly))
        }

        if let emission = applied.emission {
            AgentTurnTelemetry.send(emission, agentID: session.agentID, sessionID: session.id)
        }
        if let sink = applied.sink {
            forward(.stream(sessionID: session.id, event: applied.event), from: session, index: applied.event.index, to: sink)
        }
        if let corrected = applied.correctedModel {
            applied.sink?(.modelChanged(sessionID: session.id, model: corrected))
        }
        if let push = applied.push, let token {
            onPushNeeded?(token, push.title, push.body, push.action)
        }
        if let active = applied.activityChanged {
            onActivityChanged?(active)
        }
        if applied.stateChanged { onChatStateChanged?(session.ownerClientID) }
        if applied.queueChanged { announceQueue(of: session) }
        if applied.droppedPrompts > 0 {
            append(.notice(text: String(localized: "\(applied.droppedPrompts) queued message(s) were not sent because the chat stopped.")), to: session)
        }
        if let next = applied.releasedPrompt, !sendNow(next, to: session) {
            applied.sink?(.failed(sessionID: session.id, message: "That chat cannot be continued. Start a new one."))
        }
        if let mode = applied.restoredMode { adapter(of: session).setPermissionMode(mode) }
        if let mode = applied.announcedMode {
            applied.sink?(.permissionModeChanged(sessionID: session.id, mode: mode))
        }
        if applied.persists { persist(session) }
    }

    /// Read before the lock, for the two events that can push.
    private struct PushContext {
        var token: String?
        var presence: PhonePresence
        var decisionsOnly: Bool
    }

    static func mayPush(_ payload: AgentStreamEvent.Payload) -> Bool {
        switch payload {
        case .approvalRequested, .turnFinished: true
        default: false
        }
    }

    /// Called with the lock held.
    private func apply(
        _ payload: AgentStreamEvent.Payload,
        to session: AgentSession,
        push: PushContext
    ) -> Applied {
        let stateBefore = session.state
        var applied = Applied(event: session.transcript.append(payload))
        advance(session, by: payload, push: push, into: &applied)
        applied.emission = session.telemetry.record(payload, model: session.model)
        applied.sink = sinks.sink(for: session.ownerClientID)
        if session.state != stateBefore {
            applied.stateChanged = true
            applied.activityChanged = activityChangeLocked()
        }
        return applied
    }

    /// What the event does to the chat itself. Called with the lock held.
    private func advance(
        _ session: AgentSession, by payload: AgentStreamEvent.Payload, push: PushContext, into applied: inout Applied
    ) {
        let name = AgentCatalogue.entry(for: session.agentID)?.name ?? session.agentID
        switch payload {
        case .turnStarted:
            session.state = .working
            session.turnRecap = AgentTurnRecap()
        case .toolStarted(let call):
            session.turnRecap.started(call)
        case .toolFinished(let callID, let ok, _, _):
            session.turnRecap.finished(callID: callID, ok: ok)
        case .approvalRequested(let approvalID, let call, let reason):
            session.pendingApprovals.insert(approvalID)
            session.state = .awaitingApproval
            applied.push = approvalPush(approvalID, for: call, reason: reason, in: session, name: name, token: push.token)
        case .approvalResolved(let approvalID, _):
            session.pendingApprovals.remove(approvalID)
            if session.pendingApprovals.isEmpty, session.state == .awaitingApproval {
                session.state = .working
            }
        case .userPrompt:
            applied.persists = true
        case .textFinal(let text):
            session.lastReply = text
        case .turnFinished(let summary):
            finishTurn(summary, of: session, name: name, push: push, into: &applied)
        case .failure(let message):
            failTurn(message, of: session, into: &applied)
        case .sessionExited:
            endProcess(of: session, into: &applied)
        case .sessionReady(_, let cliSessionID, let model, _):
            adoptReady(cliSessionID: cliSessionID, model: model, of: session, into: &applied)
        case .textDelta, .thinking, .notice, .child:
            break
        }
    }

    /// Reaches the user even with the socket open: the phone may be suspended behind Picture in Picture.
    private func approvalPush(
        _ approvalID: String, for call: AgentToolCall, reason: String?, in session: AgentSession, name: String, token: String?
    ) -> (title: String, body: String, action: RelayPushAction?)? {
        guard token != nil else { return nil }
        let text = AgentNotificationText.approval(agentName: name, reason: reason, detail: call.detail, words: .localized)
        return (text.title, text.body, RelayPushAction(
            category: AgentApprovalNotification.pushCategory(for: call),
            sessionID: session.id.uuidString,
            approvalID: approvalID,
            answers: AgentApprovalNotification.pushAnswers(for: call),
            questions: AgentApprovalNotification.pushQuestions(for: call)?.relayQuestions ?? []
        ))
    }

    /// Called with the lock held.
    private func failTurn(_ message: String, of session: AgentSession, into applied: inout Applied) {
        session.state = .failed
        // The CLI has lost this conversation: a prompt must not try to resume it again.
        if message == AgentExpiry.message { session.cliSessionID = nil }
        applied.persists = true
        applied.queueChanged = !session.queue.prompts.isEmpty
        applied.droppedPrompts = session.queue.prompts.count
        _ = session.queue.release(state: .failed)
        applied.restoredMode = takeModeAfterTurn(session)
    }

    /// Called with the lock held.
    private func endProcess(of session: AgentSession, into applied: inout Applied) {
        session.state = .exited
        session.adapterLive = false
        applied.persists = true
        applied.queueChanged = applied.queueChanged || !session.queue.prompts.isEmpty
        applied.droppedPrompts = session.queue.prompts.count
        _ = session.queue.release(state: .exited)
        // No process to tell: the mode is put back on the record, which the next adapter starts from.
        if let mode = takeModeAfterTurn(session), mode != session.permissionMode {
            session.permissionMode = mode
            applied.announcedMode = mode
        }
    }

    /// Called with the lock held.
    private func adoptReady(cliSessionID: String?, model: String?, of session: AgentSession, into applied: inout Applied) {
        if let cliSessionID { session.cliSessionID = cliSessionID }
        if let model, model != session.model {
            session.model = model
            applied.correctedModel = model
        }
        applied.persists = true
    }

    /// Called with the lock held.
    private func finishTurn(_ summary: AgentTurnSummary, of session: AgentSession, name: String, push: PushContext, into applied: inout Applied) {
        session.pendingApprovals.removeAll()
        session.state = .idle
        session.lastRecap = session.turnRecap.line(words: .localized)
        applied.restoredMode = takeModeAfterTurn(session)
        applied.persists = true
        applied.queueChanged = !session.queue.prompts.isEmpty
        // Past the cap the queue waits for the person, who sends each message on from the phone.
        if !AgentSpendingGuard.holdsQueue(cap: session.spendingCap, usage: session.usage),
           case .send(let next) = session.queue.release(state: .idle) {
            applied.releasedPrompt = next
            // Busy again at once, so a message arriving before the CLI says so queues behind this one instead of racing it.
            session.state = .working
        }
        // The CLI's own answer wins: a Mac whose config pins a model keeps running it whatever the picker was told.
        if let model = summary.model, model != session.model {
            session.model = model
            applied.correctedModel = model
        }
        let alert: AgentAlertPolicy.Alert = summary.ok ? .finished : .failed
        let allowed: Bool
        switch session.finishAlert {
        case .some(let wanted): allowed = wanted && push.token != nil
        case .none:
            allowed = PushPolicy.shouldPush(presence: push.presence, hasToken: push.token != nil)
                && AgentAlertPolicy.allows(alert, decisionsOnly: push.decisionsOnly)
        }
        guard allowed else { return }
        let text = AgentNotificationText.finished(
            agentName: name, ok: summary.ok, stopped: summary.stopped, lastReply: session.lastReply,
            editedFiles: session.turnRecap.editedFiles.count, duration: summary.duration,
            recap: session.lastRecap, words: .localized
        )
        applied.push = (text.title, text.body, summary.ok ? RelayPushAction(
            category: AgentFinishedNotification.category,
            sessionID: session.id.uuidString,
            approvalID: ""
        ) : nil)
    }

    func persist(_ session: AgentSession) {
        // Taken on the queue, so saves land in the order they ran, and skipped for a chat that was closed while this waited.
        persistQueue.async { [weak self] in
            guard let self, let record = self.lock.withLock({ self.sessions[session.id] == nil ? nil : session.record }) else { return }
            do { try self.store.save(record) } catch {
                Analytics.failed(error, in: .agent)
                agentLog.error("agent chat could not be saved · \(String(describing: error), privacy: .public)")
            }
        }
    }
}
