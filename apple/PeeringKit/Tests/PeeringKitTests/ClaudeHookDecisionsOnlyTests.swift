import Foundation
import Testing

@testable import PeeringKit

@Suite("A phone that asked for decisions only is not pushed when Claude finishes a turn")
struct ClaudeHookDecisionsOnlyTests {
    private func broker(pushed: PushedTokens) -> ClaudeHookBroker {
        ClaudeHookBroker(
            tokens: { ["quiet", "loud"] },
            decisionsOnly: { $0 == "quiet" },
            push: { token, _, _, _ in pushed.add(token) }
        )
    }

    private func event(_ name: String, extra: String = "") throws -> ClaudeHookEvent {
        try #require(ClaudeHookEvent.parse(Data("""
        {"hook_event_name":"\(name)","session_id":"s1","cwd":"/work/app"\(extra)}
        """.utf8)))
    }

    @Test func aFinishedTurnSkipsThePhoneThatWantsDecisionsOnly() throws {
        let pushed = PushedTokens()
        broker(pushed: pushed).handle(try event("Stop", extra: #","last_assistant_message":"Done.""#), reply: { _ in })
        #expect(pushed.tokens == ["loud"])
    }

    @Test func aPermissionRequestStillReachesEveryPhone() throws {
        let pushed = PushedTokens()
        broker(pushed: pushed).handle(try event("PermissionRequest", extra: #","tool_name":"Bash","tool_input":{"command":"ls"}"#), reply: { _ in })
        #expect(pushed.tokens.sorted() == ["loud", "quiet"])
    }

    @Test func aQuestionStillReachesEveryPhone() throws {
        let pushed = PushedTokens()
        broker(pushed: pushed).handle(try event("Notification", extra: #","notification_type":"elicitation_dialog","message":"Which one?""#), reply: { _ in })
        #expect(pushed.tokens.sorted() == ["loud", "quiet"])
    }
}

private final class PushedTokens: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: [String] = []

    var tokens: [String] { lock.withLock { stored } }

    func add(_ token: String) { lock.withLock { stored.append(token) } }
}
