import Testing

@testable import PeeringKit

struct AgentNotificationHeadlineTests {
    private func finished(_ reply: String?) -> (title: String, body: String) {
        AgentNotificationText.finished(agentName: "Claude Code", ok: true, stopped: false, lastReply: reply)
    }

    @Test func aReplyOfOnlyBlankLinesFallsBackToTheGenericLine() {
        let generic = finished(nil).body
        #expect(finished("\n\n").body == generic)
    }

    @Test func aReplyWithLeadingBlankLinesUsesItsFirstRealLine() {
        #expect(finished("\n\nDone, the build passes.\nMore detail").body == "Done, the build passes.")
    }
}
