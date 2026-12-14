import Foundation
import RemoteCore
import Testing

@testable import PeeringKit

struct AgentClaudeSessionFileReadingTests {
    private func assistant(id: String, input: Int, cacheRead: Int = 0, cacheWrite: Int = 0, output: Int, text: String = "ok") -> String {
        #"{"type":"assistant","message":{"id":"\#(id)","role":"assistant","content":[{"type":"text","text":"\#(text)"}],"usage":{"input_tokens":\#(input),"cache_read_input_tokens":\#(cacheRead),"cache_creation_input_tokens":\#(cacheWrite),"output_tokens":\#(output)}}}"#
    }

    @Test func theLastReplyIsTheLastNonBlankAssistantText() {
        let tail = [assistant(id: "m1", input: 1, output: 1, text: "first"), assistant(id: "m2", input: 1, output: 1, text: "   ")].joined(separator: "\n")
        #expect(AgentClaudeSessionFile.lastReply(in: tail)?.contains("first") == true)
    }

    @Test func aFileWithNoAssistantTextHasNoLastReply() {
        #expect(AgentClaudeSessionFile.lastReply(in: #"{"type":"user","message":{"role":"user","content":"hi"}}"#) == nil)
        #expect(AgentClaudeSessionFile.lastReply(in: "") == nil)
    }

    @Test func usageSumsEveryMessageAndTakesTheContextFromTheLastCall() throws {
        let text = [
            assistant(id: "m1", input: 10, cacheRead: 100, cacheWrite: 5, output: 20),
            assistant(id: "m2", input: 1, cacheRead: 200, cacheWrite: 0, output: 3),
        ].joined(separator: "\n")
        let usage = try #require(AgentClaudeSessionFile.usage(from: text))
        #expect(usage.inputTokens == 16)
        #expect(usage.cachedTokens == 300)
        #expect(usage.outputTokens == 23)
        #expect(usage.contextUsedTokens == 204)
    }

    @Test func aMessageWrittenOncePerBlockIsCountedOnce() throws {
        let text = [assistant(id: "m1", input: 10, output: 5), assistant(id: "m1", input: 10, output: 5)].joined(separator: "\n")
        let usage = try #require(AgentClaudeSessionFile.usage(from: text))
        #expect(usage.inputTokens == 10)
        #expect(usage.outputTokens == 5)
    }

    @Test func aSideChainsUsageIsLeftOut() {
        let side = assistant(id: "m1", input: 10, output: 5).replacingOccurrences(of: #""type":"assistant""#, with: #""type":"assistant","isSidechain":true"#)
        #expect(AgentClaudeSessionFile.usage(from: side) == nil)
    }

    @Test func aCallWithNoTokensIsIgnored() {
        #expect(AgentClaudeSessionFile.usage(from: assistant(id: "m1", input: 0, output: 0)) == nil)
        #expect(AgentClaudeSessionFile.usage(from: "") == nil)
    }

    @Test func settlingFailsAToolCallThatNeverFinishedAndClosesTheTurn() throws {
        let call = AgentToolCall(id: "t1", name: "Bash", title: "Bash", detail: "ls")
        let settled = AgentClaudeSessionFile.settled([.toolStarted(call: call)])
        #expect(settled.count == 3)
        guard case .toolFinished(let id, let ok, _, _) = settled[1] else { Issue.record("no closing tool event"); return }
        #expect(id == "t1")
        #expect(!ok)
        guard case .turnFinished = try #require(settled.last) else { Issue.record("turn left open"); return }
    }

    @Test func settlingLeavesAFinishedToolCallAlone() {
        let call = AgentToolCall(id: "t1", name: "Bash", title: "Bash", detail: "ls")
        let settled = AgentClaudeSessionFile.settled([
            .toolStarted(call: call), .toolFinished(callID: "t1", ok: true, output: nil, truncated: false),
        ])
        #expect(settled.count == 3)
        guard case .toolFinished(_, let ok, _, _) = settled[1] else { Issue.record("wrong event"); return }
        #expect(ok)
    }

    @Test func aPromptMadeOfTextBlocksIsJoined() {
        let object: [String: Any] = ["type": "user", "message": ["content": [["type": "text", "text": "one"], ["type": "text", "text": "two"]]]]
        #expect(AgentClaudeSessionFile.prompt(in: object) == "one\ntwo")
    }

    @Test func aToolResultIsNotAPrompt() {
        let object: [String: Any] = ["type": "user", "message": ["content": [["type": "tool_result", "content": "x"]]]]
        #expect(AgentClaudeSessionFile.prompt(in: object) == nil)
    }

    @Test func aMessageWithNoContentIsNotAPrompt() {
        let object: [String: Any] = ["type": "user", "message": ["role": "user"]]
        #expect(AgentClaudeSessionFile.prompt(in: object) == nil)
    }

    @Test func aMultiLineTitleIsCutAtItsFirstLine() {
        let line = #"{"type":"user","cwd":"/a","message":{"role":"user","content":"first line\nsecond line"}}"#
        #expect(AgentClaudeSessionFile.summary(head: line, tail: "")?.title == "first line")
    }

    @Test func aUsageBlockMissingSomeCountersReadsThemAsZero() throws {
        let line = #"{"type":"assistant","message":{"id":"m1","role":"assistant","content":[],"usage":{"output_tokens":9}}}"#
        let usage = try #require(AgentClaudeSessionFile.usage(from: line))
        #expect(usage.inputTokens == 0)
        #expect(usage.cachedTokens == 0)
        #expect(usage.outputTokens == 9)
    }

    @Test func nonTextBlocksAreLeftOutOfAPrompt() {
        let object: [String: Any] = ["type": "user", "message": ["content": [["type": "image", "source": "x"], ["type": "text", "text": "look"]]]]
        #expect(AgentClaudeSessionFile.prompt(in: object) == "look")
    }
}
