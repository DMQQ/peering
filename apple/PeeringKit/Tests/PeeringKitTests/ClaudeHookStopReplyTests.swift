import Foundation
import Testing

@testable import PeeringKit

@Suite("The words of the push for a finished terminal turn")
struct ClaudeHookStopReplyTests {
    private func stop(_ extra: String = "") throws -> ClaudeHookEvent {
        try #require(ClaudeHookEvent.parse(Data("""
        {"hook_event_name":"Stop","session_id":"s1","cwd":"/work/app","transcript_path":"/t.jsonl"\(extra)}
        """.utf8)))
    }

    private func body(pushedFor event: ClaudeHookEvent) -> String {
        let pushed = PushedBody()
        ClaudeHookBroker(tokens: { ["token"] }, push: { _, _, body, _ in pushed.set(body) }).handle(event, reply: { _ in })
        return pushed.body
    }

    @Test("the reply the hook carries is the push, with no transcript read")
    func theHooksOwnReplyIsUsed() throws {
        let event = try stop(#","last_assistant_message":"Both screens are fixed.\nDetails follow.""#)
        #expect(!event.needsReplyFromTranscript)
        #expect(body(pushedFor: event) == "Both screens are fixed.")
    }

    @Test("a hook with no reply, or a blank one, asks for the transcript")
    func aMissingReplyFallsBackToTheTranscript() throws {
        #expect(try stop().needsReplyFromTranscript)
        #expect(try stop(#","last_assistant_message":"  \n""#).needsReplyFromTranscript)
    }

    @Test("only a finished turn reads a transcript")
    func otherHooksNeverReadTheTranscript() throws {
        let event = try #require(ClaudeHookEvent.parse(Data(#"{"hook_event_name":"Notification","session_id":"s1","message":"hi"}"#.utf8)))
        #expect(!event.needsReplyFromTranscript)
    }
}

/// `@unchecked Sendable`: `text` is guarded by `lock`.
private final class PushedBody: @unchecked Sendable {
    private let lock = NSLock()
    private var text = ""

    var body: String { lock.withLock { text } }
    func set(_ body: String) { lock.withLock { text = body } }
}
