import Foundation
import Testing

@testable import PeeringKit

@Suite("The push for a finished terminal turn says what Claude replied")
struct ClaudeStopPushTests {
    @Test func theStopPushCarriesTheFirstLineOfClaudesLastReply() throws {
        let parsed = try #require(ClaudeHookEvent.parse(Data("""
        {"hook_event_name":"Stop","session_id":"s1","cwd":"/work/app","stop_hook_active":false,"transcript_path":"/tmp/s1.jsonl"}
        """.utf8)))
        #expect(parsed.transcriptPath == "/tmp/s1.jsonl")
        let event = parsed.with(lastAssistantMessage: "\nFixed the race and installed the host.\nDetails follow.")
        let pushed = PushedText()
        let broker = ClaudeHookBroker(tokens: { ["token"] }, push: { _, title, body, _ in pushed.set(title, body) })
        broker.handle(event, reply: { _ in })
        #expect(pushed.title == "Claude Code in app finished")
        #expect(pushed.body == "Fixed the race and installed the host.")
    }

    @Test func theLastReplyIsClaudesFinalTextInTheTranscriptTail() {
        let tail = """
        {"type":"assistant","message":{"role":"assistant","content":[{"type":"text","text":"Earlier answer."}]}}
        {"type":"user","message":{"role":"user","content":"next"}}
        {"type":"assistant","message":{"role":"assistant","content":[{"type":"text","text":"Committed both fixes."}]}}
        {"type":"system","subtype":"stop_hook_summary"}
        """
        #expect(AgentClaudeSessionFile.lastReply(in: tail) == "Committed both fixes.")
    }
}
