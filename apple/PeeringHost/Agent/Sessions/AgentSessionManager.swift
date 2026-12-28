import Foundation
import PeeringKit
import os
import RemoteCore

final class AgentSessionManager: @unchecked Sendable {
    typealias Sink = @Sendable (AgentEvent) -> Void

    static var chatAgents: [String: String] { AgentCatalogue.names }

    private static let replayChunkBytes = 64 * 1024

    /// Guards every `var` of this class, and every ``AgentSession`` in ``sessions``.
    let lock = NSLock()
    var sessions: [UUID: AgentSession] = [:]
    /// Where each client's chats send their events, by the connection that asked. Guarded by `lock`.
    var sinks = ClientSinks<UUID, Sink>()
    /// Events held back for a client whose connection is backed up. Guarded by `lock`.
    var outputs: [String: HeldOutput<UUID, AgentEvent>] = [:]
    /// Whether any chat was busy when that was last reported. Guarded by `lock`.
    var wasActive = false
    /// When each conversation this app closed was last ours, by CLI session id. Guarded by `lock`.
    var releasedConversations = ReleasedConversations()

    let store: AgentSessionDiskStore
    let persistQueue = DispatchQueue(label: "pl.dmq.peering.host.agent.persist", qos: .utility)

    /// Sends a push to a phone's token: title, body, and the action its notification can answer with.
    let onPushNeeded: @Sendable (String, String, String, RelayPushAction?) -> Void
    let onActivityChanged: @Sendable (Bool) -> Void
    /// Where a phone is, for deciding whether a finished turn is pushed.
    let presence: @Sendable (String) -> PhonePresence

    /// What can only be set once this manager exists, each read and written under `lock` and called after it.
    private var chatStateChanged: (@Sendable (String) -> Void)?
    private var routineHandler: (@Sendable (String, AgentRequestRoute.RoutineRequest, @escaping Sink) -> Void)?
    private var approvalResolver: (@Sendable (String, AgentApprovalDecision) -> Bool)?

    /// Called with the owner when one of its chats changes state.
    var onChatStateChanged: (@Sendable (String) -> Void)? {
        get { lock.withLock { chatStateChanged } }
        set { lock.withLock { chatStateChanged = newValue } }
    }

    /// Takes the routine requests.
    var routineRequests: (@Sendable (String, AgentRequestRoute.RoutineRequest, @escaping Sink) -> Void)? {
        get { lock.withLock { routineHandler } }
        set { lock.withLock { routineHandler = newValue } }
    }

    /// Set by the host once the listener is up, so a phone's first request can arrive before it.
    var externalApprovals: (@Sendable (String, AgentApprovalDecision) -> Bool)? {
        get { lock.withLock { approvalResolver } }
        set { lock.withLock { approvalResolver = newValue } }
    }

    init(
        store: AgentSessionDiskStore = AgentSessionManager.defaultStore(),
        presence: @escaping @Sendable (String) -> PhonePresence,
        onPushNeeded: @escaping @Sendable (String, String, String, RelayPushAction?) -> Void,
        onActivityChanged: @escaping @Sendable (Bool) -> Void
    ) {
        self.store = store
        self.presence = presence
        self.onPushNeeded = onPushNeeded
        self.onActivityChanged = onActivityChanged
        restore()
    }

    deinit {
        let active = lock.withLock { Array(sessions.values) }
        for session in active { adapter(of: session).stop() }
    }

    private static func defaultStore() -> AgentSessionDiskStore {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let bundle = Bundle.main.bundleIdentifier ?? "pl.dmq.peering.host"
        return AgentSessionDiskStore(directory: support.appendingPathComponent(bundle).appendingPathComponent("AgentChats"))
    }

    /// What a Live Activity needs to know about one phone's chats: which exist and what each is doing.
    func liveActivityObservations(for clientID: String) -> [LiveActivityChatTracker.Observed] {
        lock.withLock {
            sessions.values
                .filter { $0.ownerClientID == clientID }
                .map { LiveActivityChatTracker.Observed(id: $0.id.uuidString, state: $0.state, recap: $0.lastRecap) }
        }
    }

    /// The chat as a phone is told of it. What its adapter offers and Codex's model file are asked for before the lock is taken, not under it.
    func info(of session: AgentSession) -> AgentSessionInfo {
        let permissionModes = adapter(of: session).permissionModes
        let modelChoices = session.agentID == CodexAdapter.command ? CodexModelCache.visibleModels() : nil
        return lock.withLock { session.info(permissionModes: permissionModes, modelChoices: modelChoices) }
    }

    /// Chats come back idle and without a process: the CLI is started again by the first thing sent to one.
    private func restore() {
        let now = Date()
        var records: [AgentSessionRecord] = []
        for (record, lastActivity) in store.loadAllWithActivity() {
            if AgentChatRetirement.isRetired(
                agentID: record.agentID, cliSessionID: record.cliSessionID, lastActivity: lastActivity, now: now
            ) {
                do { try store.archive(record.id) } catch {
                    agentLog.error("retired agent chat could not be archived · \(String(describing: error), privacy: .public)")
                }
            } else {
                records.append(record)
            }
        }
        let restored = records.compactMap { record -> AgentSession? in
            guard let entry = AgentCatalogue.entry(for: record.agentID) else { return nil }
            let adapter = entry.make(URL(fileURLWithPath: record.directory), AgentResume(
                cliSessionID: record.cliSessionID, model: record.model, permissionMode: record.permissionMode
            ))
            let session = AgentSession(restoring: record, adapter: adapter)
            // An ask the old process was waiting on can never be answered now.
            for approvalID in session.transcript.unresolvedApprovalIDs {
                session.transcript.append(.approvalResolved(approvalID: approvalID, decision: .deny))
            }
            return session
        }
        lock.withLock {
            for session in restored { sessions[session.id] = session }
        }
        do { try store.pruneArchive(now: now) } catch {
            agentLog.error("agent chat archive could not be pruned · \(String(describing: error), privacy: .public)")
        }
        if !records.isEmpty { agentLog.notice("agent chats restored · \(records.count)") }
    }

    /// One connection of a client has gone, and the client may have another: its chats stop sending through the one that went.
    func connectionEnded(_ connection: UUID, clientID: String) {
        lock.withLock { sinks.connectionEnded(connection, of: clientID) }
    }

    func disconnect(clientID: String) {
        lock.withLock {
            outputs.removeValue(forKey: clientID)
            sinks.clientGone(clientID)
        }
    }

    // MARK: - Replay

    func replay(_ session: AgentSession, since: UInt64, sink: @escaping Sink) {
        let (chunks, truncated) = lock.withLock {
            (session.transcript.chunks(since: since, byteBudget: Self.replayChunkBytes), session.transcript.truncatedAtFront)
        }
        guard !chunks.isEmpty else {
            sink(.replay(sessionID: session.id, events: [], isLast: true, truncatedAtFront: truncated))
            return
        }
        for (index, chunk) in chunks.enumerated() {
            sink(.replay(
                sessionID: session.id,
                events: chunk,
                isLast: index == chunks.count - 1,
                truncatedAtFront: truncated
            ))
        }
    }
}
