import Foundation
import RemoteCore
import Testing

struct AgentThinkingWireTests {
    private let sessionID = UUID()

    private func event(_ index: UInt64, _ payload: AgentStreamEvent.Payload) -> AgentStreamEvent {
        AgentStreamEvent(index: index, payload: payload)
    }

    @Test func helloFlagRoundTrips() throws {
        let hello = ClientHello(clientID: "a", clientName: "Phone", protocolVersion: 1, wantsPairing: false, readsAgentThinking: true)
        let decoded = try MessageCodec.decode(ClientHello.self, from: MessageCodec.encode(hello))
        #expect(decoded.readsAgentThinking == true)
    }

    @Test func helloFromAnOlderClientReadsAsNotReadingThinking() throws {
        let json = #"{"clientID":"a","clientName":"Phone","protocolVersion":1,"wantsPairing":false}"#
        let hello = try MessageCodec.decode(ClientHello.self, from: Data(json.utf8))
        #expect(hello.readsAgentThinking == nil)
    }

    @Test func liveThinkingIsWithheldFromAClientThatCannotReadIt() {
        let live = AgentEvent.stream(sessionID: sessionID, event: event(3, .thinking(text: "Hm.")))
        #expect(live.deliverable(readsThinking: false) == nil)
        #expect(live.deliverable(readsThinking: true) == live)
    }

    @Test func subagentThinkingIsWithheldToo() {
        let nested = AgentEvent.stream(sessionID: sessionID, event: event(4, .child(parentCallID: "t", event: .thinking(text: "Hm."))))
        #expect(nested.deliverable(readsThinking: false) == nil)
    }

    @Test func otherLiveEventsPassUnchanged() {
        let reply = AgentEvent.stream(sessionID: sessionID, event: event(5, .textFinal(text: "Done.")))
        #expect(reply.deliverable(readsThinking: false) == reply)
    }

    @Test func replayAndPeekLoseOnlyTheirThinking() {
        let events = [event(1, .userPrompt(text: "Go")), event(2, .thinking(text: "Hm.")), event(3, .textFinal(text: "Done."))]
        let kept = [events[0], events[2]]
        let replay = AgentEvent.replay(sessionID: sessionID, events: events, isLast: true, truncatedAtFront: false)
        #expect(replay.deliverable(readsThinking: false) == .replay(sessionID: sessionID, events: kept, isLast: true, truncatedAtFront: false))
        let peek = AgentEvent.resumablePeek(cliSessionID: "c", events: events)
        #expect(peek.deliverable(readsThinking: false) == .resumablePeek(cliSessionID: "c", events: kept))
        #expect(peek.deliverable(readsThinking: true) == peek)
    }

    @Test func thinkingDecodesAfterEncoding() throws {
        let original = event(7, .thinking(text: "Hm."))
        #expect(try MessageCodec.decode(AgentStreamEvent.self, from: MessageCodec.encode(original)) == original)
    }
}
