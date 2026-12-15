import Foundation
import PeeringKit
import RemoteCore

/// What a list card needs from a chat, and nothing that changes on every streamed token: reading the transcripts made every tab switch compete with a redraw of the whole page.
struct AgentCardDigest: Identifiable, Equatable {
    let id: UUID
    let agentID: String
    let title: String
    let directory: String
    let state: AgentSessionState
    let preview: String?
    let activity: String?
    let plan: AgentPlanProgress?
    /// The end of the conversation, which the card draws small; empty until the conversation is read.
    let recent: [AgentTranscriptItem]
    let createdAt: Date
    /// When the chat was stopped, if this run watched it happen; otherwise when it began. What History sorts a paused chat by.
    let pausedAt: Date

    /// Stopped on purpose and kept: it has no process and does not count against the open chats.
    let isPaused: Bool

    var isLive: Bool { state != .exited && state != .failed && !isPaused }

    init(_ session: RemoteAgentSession, pauses: AgentPauseClock = AgentPauseClock()) {
        id = session.id
        agentID = session.agentID
        title = session.title
        directory = session.directory
        createdAt = session.createdAt
        pausedAt = pauses.date(for: session.id, fallback: session.createdAt)
        state = session.state
        activity = session.transcript.activity
        plan = session.transcript.planProgress
        preview = session.transcript.preview
        recent = session.transcript.recentItems(characters: Self.recentCharacters, limit: 12)
        isPaused = AgentPause.isPaused(session.transcript)
    }

    /// A card shows about 1,200 characters of reply at phone width; twice that, so a row taller than its text suggests still leaves the top filled.
    private static let recentCharacters = 2_400
}
