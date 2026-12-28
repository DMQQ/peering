import Foundation
import PeeringKit
import RemoteCore

/// One chat as the manager holds it. Every `var` is read and written under the manager's lock once the chat is in its table.
final class AgentSession: @unchecked Sendable {
    let id: UUID
    let ownerClientID: String
    /// Set on a routine's chat: true tells the phone when the run ends wherever it is, false never does. Nil leaves it to the phone's own alert settings.
    let finishAlert: Bool?
    let agentID: String
    let title: String
    let directory: String
    let createdAt: Date

    var adapter: any AgentAdapter
    /// False for a chat read back from disk and for one whose CLI has ended: the next thing sent to it starts a new adapter.
    var adapterLive: Bool
    var transcript: AgentTranscriptBuffer
    var state: AgentSessionState = .idle
    var pendingApprovals: Set<String> = []
    var cliSessionID: String?
    var model: String?
    var permissionMode: AgentPermissionMode
    var usage: AgentUsage?
    var lastReply: String?
    /// What the running turn has done, for the line the finished notification and the Live Activity show.
    var turnRecap = AgentTurnRecap()
    var lastRecap: String?
    /// Set from the phone. Past it, the queue waits for the person.
    var spendingCap: AgentSpendingCap?
    /// The mode in force before the chat entered plan mode, which approving the plan returns to.
    var modeBeforePlan: AgentPermissionMode?
    /// Set when a plan was approved with edits allowed for the turn: the mode to put back when the turn ends.
    var modeAfterTurn: AgentPermissionMode?
    var telemetry = AgentTurnTelemetry()
    /// Messages waiting behind the running turn.
    var queue = AgentPromptQueue()

    /// Made under the manager's lock, so it asks the adapter nothing: the mode the chat starts in is the caller's to read first.
    init(
        ownerClientID: String,
        agentID: String,
        title: String,
        directory: String,
        adapter: any AgentAdapter,
        permissionMode: AgentPermissionMode,
        finishAlert: Bool? = nil
    ) {
        id = UUID()
        createdAt = Date()
        self.ownerClientID = ownerClientID
        self.finishAlert = finishAlert
        self.agentID = agentID
        self.title = title
        self.directory = directory
        self.adapter = adapter
        adapterLive = true
        transcript = AgentTranscriptBuffer()
        self.permissionMode = permissionMode
    }

    /// A chat read back from disk. Idle whatever it was doing when the host went away, and not live.
    init(restoring record: AgentSessionRecord, adapter: any AgentAdapter) {
        id = record.id
        createdAt = record.createdAt
        ownerClientID = record.ownerClientID
        finishAlert = nil
        agentID = record.agentID
        title = record.title
        directory = record.directory
        self.adapter = adapter
        adapterLive = false
        transcript = AgentTranscriptBuffer(
            restoring: record.events, nextIndex: record.nextIndex, truncatedAtFront: record.truncatedAtFront
        )
        cliSessionID = record.cliSessionID
        model = record.model
        permissionMode = record.permissionMode
        usage = record.usage
        spendingCap = record.spendingCap
    }

    var resume: AgentResume {
        AgentResume(cliSessionID: cliSessionID, model: model, permissionMode: permissionMode)
    }

    /// The two arguments come from outside the lock this is called under. See ``AgentSessionManager/info(of:)``.
    func info(permissionModes: [AgentPermissionMode], modelChoices: [String]?) -> AgentSessionInfo {
        AgentSessionInfo(
            id: id,
            agentID: agentID,
            title: title,
            directory: directory,
            state: state,
            lastIndex: transcript.lastIndex,
            model: model,
            permissionMode: permissionMode,
            permissionModes: permissionModes,
            modelChoices: modelChoices,
            usage: usage,
            createdAt: createdAt
        )
    }

    var record: AgentSessionRecord {
        AgentSessionRecord(
            id: id,
            ownerClientID: ownerClientID,
            agentID: agentID,
            title: title,
            directory: directory,
            createdAt: createdAt,
            cliSessionID: cliSessionID,
            model: model,
            permissionMode: permissionMode,
            usage: usage,
            events: transcript.events,
            nextIndex: transcript.nextIndex,
            truncatedAtFront: transcript.truncatedAtFront,
            spendingCap: spendingCap
        )
    }

    var hasHistory: Bool {
        transcript.events.contains { if case .userPrompt = $0.payload { true } else { false } }
    }

    var isBusy: Bool {
        state == .working || state == .awaitingApproval
    }
}
