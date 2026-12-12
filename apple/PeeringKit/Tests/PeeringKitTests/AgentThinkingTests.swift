import Foundation
import PeeringKit
import RemoteCore
import Testing

struct AgentThinkingTests {
    @Test func claudeThinkingBlockBecomesThinkingBeforeTheReply() {
        var stream = AgentClaudeStream()
        let line = #"{"type":"assistant","message":{"content":[{"type":"thinking","thinking":"Check the tests first.","signature":"x"},{"type":"text","text":"Done."}]}}"#
        #expect(stream.receive(line: line) == [.thinking(text: "Check the tests first."), .textFinal(text: "Done.")])
    }

    @Test func claudeRedactedOrEmptyThinkingIsSkipped() {
        var stream = AgentClaudeStream()
        let empty = #"{"type":"assistant","message":{"content":[{"type":"thinking","thinking":"","signature":"x"}]}}"#
        let redacted = #"{"type":"assistant","message":{"content":[{"type":"redacted_thinking","data":"abc"}]}}"#
        #expect(stream.receive(line: empty) == [])
        #expect(stream.receive(line: redacted) == [])
    }

    @Test func claudeSubagentThinkingIsFiledUnderItsCall() {
        var stream = AgentClaudeStream()
        let line = #"{"type":"assistant","parent_tool_use_id":"task_1","message":{"content":[{"type":"thinking","thinking":"Look in Sources."}]}}"#
        #expect(stream.receive(line: line) == [.child(parentCallID: "task_1", event: .thinking(text: "Look in Sources."))])
    }

    @Test func codexCompletedReasoningBecomesThinking() {
        var stream = AgentCodexStream(directory: "/tmp")
        let line = #"{"type":"item.completed","item":{"id":"item_0","type":"reasoning","text":"**Reading the repo**"}}"#
        #expect(stream.receive(line: line) == [.thinking(text: "**Reading the repo**")])
    }

    @Test func codexEmptyReasoningIsSkipped() {
        var stream = AgentCodexStream(directory: "/tmp")
        let line = #"{"type":"item.completed","item":{"id":"item_0","type":"reasoning","text":""}}"#
        #expect(stream.receive(line: line) == [])
    }

    @Test func consecutiveThinkingMergesIntoOneItem() {
        var transcript = AgentTranscript()
        transcript.apply(.userPrompt(text: "Fix it"))
        transcript.apply(.thinking(text: "First."))
        transcript.apply(.thinking(text: "Second."))
        transcript.apply(.textFinal(text: "Fixed."))
        transcript.apply(.thinking(text: "Third."))
        let thoughts = transcript.items.compactMap { item -> String? in
            if case .thinking(_, let text) = item { return text }
            return nil
        }
        #expect(thoughts == ["First.\n\nSecond.", "Third."])
        #expect(transcript.items.count == 4)
    }

    @Test func thinkingDoesNotCloseAStreamingReply() {
        var transcript = AgentTranscript()
        transcript.apply(.textDelta(text: "Part"))
        transcript.apply(.thinking(text: "Hm."))
        transcript.apply(.textFinal(text: "Part and whole."))
        let replies = transcript.items.compactMap { item -> String? in
            if case .reply(_, let text) = item { return text }
            return nil
        }
        #expect(replies == ["Part and whole."])
    }
}
