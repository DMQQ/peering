import Foundation
import RemoteCore
import Testing

@testable import PeeringKit

struct RemoteAgentSessionTests {
    private func info(state: AgentSessionState = .working, modes: [AgentPermissionMode]? = nil, choices: [String]? = nil) -> AgentSessionInfo {
        AgentSessionInfo(
            id: UUID(), agentID: "claude", title: "Fix login", directory: "/work/app", state: state, lastIndex: 7,
            model: "opus", permissionMode: nil, permissionModes: modes, modelChoices: choices, usage: AgentUsage(),
            createdAt: Date(timeIntervalSince1970: 100)
        )
    }

    @Test func aSessionCopiesWhatTheListingSaid() {
        let listing = info(choices: ["opus", "sonnet"])
        let session = RemoteAgentSession(listing)
        #expect(session.id == listing.id)
        #expect(session.agentID == "claude")
        #expect(session.title == "Fix login")
        #expect(session.directory == "/work/app")
        #expect(session.model == "opus")
        #expect(session.modelChoices == ["opus", "sonnet"])
        #expect(session.createdAt == Date(timeIntervalSince1970: 100))
        #expect(session.usage == AgentUsage())
    }

    @Test func missingChoicesInTheListingBecomeEmptyLists() {
        let session = RemoteAgentSession(info())
        #expect(session.permissionModes.isEmpty)
        #expect(session.modelChoices.isEmpty)
    }

    @Test func untilHistoryArrivesTheListingsStateIsTheState() {
        let session = RemoteAgentSession(info(state: .awaitingApproval))
        #expect(!session.isLoaded)
        #expect(session.state == .awaitingApproval)
    }

    @Test func onceHistoryIsLoadedTheTranscriptsStateWins() {
        var session = RemoteAgentSession(info(state: .working))
        session.isLoaded = true
        #expect(session.state == session.transcript.state)
    }

    @Test func aSessionWithNoTurnsIsEmpty() {
        #expect(RemoteAgentSession(info()).isEmpty)
    }
}
