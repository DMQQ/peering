import RemoteCore
import Testing

@testable import PeeringKit

@Suite struct AgentStreamResumeTests {
    private func sessionsAnnounced(_ events: [AgentStreamEvent.Payload]) -> [String?] {
        events.compactMap { if case .sessionReady(_, let id, _, _) = $0 { return id } else { return nil } }
    }

    @Test func aResumedOpenCodeSessionIsNotAnnouncedAgainForEveryLine() {
        var stream = AgentOpenCodeStream(directory: "/tmp", cliSessionID: "ses_1")
        let first = stream.receive(line: #"{"type":"step_start","sessionID":"ses_1"}"#)
        let second = stream.receive(line: #"{"type":"step_start","sessionID":"ses_1"}"#)
        #expect(sessionsAnnounced(first + second).isEmpty)
    }

    @Test func openCodeStartingAFreshSessionAnnouncesItOnceAndRemembersIt() {
        var stream = AgentOpenCodeStream(directory: "/tmp", cliSessionID: "ses_old")
        let first = stream.receive(line: #"{"type":"step_start","sessionID":"ses_new"}"#)
        let second = stream.receive(line: #"{"type":"step_start","sessionID":"ses_new"}"#)
        #expect(sessionsAnnounced(first) == ["ses_new"])
        #expect(sessionsAnnounced(second).isEmpty)
        #expect(stream.cliSessionID == "ses_new")
    }

    @Test func codexAdoptsTheThreadItsCLIReportsOverTheOneItWasResumedWith() {
        var stream = AgentCodexStream(directory: "/tmp", cliSessionID: "thread-1")
        let events = stream.receive(line: #"{"type":"thread.started","thread_id":"thread-2"}"#)
        #expect(sessionsAnnounced(events) == ["thread-2"])
        #expect(stream.cliSessionID == "thread-2")
    }

    @Test func anUnreadableLineBecomesANoticeAndKeepsTheSession() {
        var stream = AgentCodexStream(directory: "/tmp", cliSessionID: "thread-1")
        let events = stream.receive(line: "not json")
        #expect(events.count == 1)
        #expect(stream.cliSessionID == "thread-1")
    }
}
