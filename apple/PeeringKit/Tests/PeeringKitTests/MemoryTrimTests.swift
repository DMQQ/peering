import Foundation
import RemoteCore
import Testing

@testable import PeeringKit

@Suite("Trimming under memory pressure")
struct MemoryTrimTests {
    @Test func aTerminalKeepsTheNewestBytes() {
        var terminal = RemoteTerminal(id: UUID(), name: "sh", isRunning: true)
        terminal.output = Data("abcdefghij".utf8)
        terminal.trimOutput(keeping: 4)
        #expect(String(decoding: terminal.output, as: UTF8.self) == "ghij")
    }

    @Test func aShortTerminalIsUntouched() {
        var terminal = RemoteTerminal(id: UUID(), name: "sh", isRunning: true)
        terminal.output = Data("abc".utf8)
        terminal.trimOutput(keeping: 4)
        #expect(String(decoding: terminal.output, as: UTF8.self) == "abc")
    }

    @Test func aSmallTranscriptSurvivesATrim() {
        let before = transcript(replyBytes: [100, 100])
        var trimmed = before
        trimmed.trimForMemoryPressure()
        #expect(trimmed == before)
        #expect(!trimmed.truncatedAtFront)
    }

    @Test func aLargeTranscriptLosesWholeTurnsFromTheFrontUntilItFits() {
        var transcript = transcript(replyBytes: [budget, budget / 2, budget / 4])
        transcript.trimForMemoryPressure()
        #expect(prompts(transcript) == ["1", "2"])
        #expect(transcript.items.count == 4)
        #expect(transcript.truncatedAtFront)
    }

    @Test func theLatestTurnIsKeptHoweverLarge() {
        var transcript = transcript(replyBytes: [10, budget * 2])
        transcript.trimForMemoryPressure()
        #expect(prompts(transcript) == ["1"])
        #expect(transcript.items.count == 2)

        let alone = transcript
        transcript.trimForMemoryPressure()
        #expect(transcript == alone)
    }

    private let budget = AgentLimits.memoryPressureTranscriptBytes

    /// One turn per reply, each prompt being the turn's number.
    private func transcript(replyBytes: [Int]) -> AgentTranscript {
        var transcript = AgentTranscript()
        for (turn, bytes) in replyBytes.enumerated() {
            transcript.apply(.userPrompt(text: String(turn)))
            transcript.apply(.textFinal(text: String(repeating: "x", count: bytes)))
        }
        return transcript
    }

    private func prompts(_ transcript: AgentTranscript) -> [String] {
        transcript.items.compactMap { item in
            if case .user(_, let text) = item { return text }
            return nil
        }
    }

    /// A call's diff and detail are text the transcript holds, so they count while it is held and not only when it is dropped.
    @Test func editsCountTowardsWhatIsTrimmed() {
        var transcript = AgentTranscript()
        for turn in 0..<4 {
            transcript.apply(.userPrompt(text: String(turn)))
            let diff = String(repeating: "x", count: budget / 2)
            transcript.apply(.toolStarted(call: AgentToolCall(id: "t\(turn)", name: "Edit", title: "Edit", diff: diff)))
        }
        transcript.trimForMemoryPressure()
        #expect(prompts(transcript) == ["3"])
    }

    @Test func droppingAnEditDoesNotHideTheTextThatIsLeft() {
        var transcript = AgentTranscript()
        transcript.apply(.userPrompt(text: "0"))
        transcript.apply(.toolStarted(call: AgentToolCall(id: "t", name: "Edit", title: "Edit", diff: String(repeating: "x", count: budget))))
        for turn in 1...3 {
            transcript.apply(.userPrompt(text: String(turn)))
            transcript.apply(.textFinal(text: String(repeating: "x", count: budget * 3 / 4)))
        }
        transcript.trimForMemoryPressure()
        #expect(prompts(transcript) == ["3"])
    }
}
