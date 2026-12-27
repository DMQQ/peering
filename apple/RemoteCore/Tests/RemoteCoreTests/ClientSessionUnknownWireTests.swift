import Foundation
import Testing

@testable import RemoteCore

private func agentEvents(_ log: SessionLog) -> [AgentEvent] {
    log.all.compactMap { if case .agent(let event) = $0 { return event } else { return nil } }
}

private func terminalEvents(_ log: SessionLog) -> [TerminalEvent] {
    log.all.compactMap { if case .terminal(let event) = $0 { return event } else { return nil } }
}

private func json(_ text: String, as kind: MessageKind) -> Frame { Frame(kind: kind, payload: Data(text.utf8)) }

extension ClientPairingTests.Reconnect {
    @Test func anUnknownFrameKindFromTheMacLeavesTheFramesEitherSideDeliveredAndTheSessionReady() async throws {
        try await withPairedMac { mac, session, log, _ in
            let (control, _) = try await bringUp(mac, session, log)
            let macSide = AnsweringMac(control, answersPings: true)

            control.send(.textFocus, TextFocus(isEditable: true))
            control.quic.sendUnframed(wireFrame(rawKind: 0x7E, payload: Data("from a newer Mac".utf8)), onStreamOf: .textFocus)
            control.send(.fieldState, FieldState(text: "after", selectionLocation: 0, selectionLength: 0, caret: nil))

            let fieldArrived = await log.wait(within: 5) { $0.all.contains { if case .fieldState = $0 { return true } else { return false } } }
            #expect(fieldArrived, "the frame after the unknown one never arrived: \(log.phases)")
            let focus = log.all.firstIndex { if case .textFocus = $0 { return true } else { return false } }
            let field = log.all.firstIndex { if case .fieldState = $0 { return true } else { return false } }
            #expect(focus != nil && field != nil && (focus ?? 0) < (field ?? 0), "the two known frames did not both arrive in order")
            #expect(session.phase == .ready, "\(log.phases)")
            #expect(log.failure == nil)

            session.send(.lockScreen)
            #expect(await waitUntil(within: 5) { macSide.commands.contains(.lockScreen) }, "nothing flowed to the Mac afterwards")
            control.send(.textFocus, TextFocus(isEditable: false))
            let later = await log.wait(within: 5) { $0.all.contains { if case .textFocus(let focus) = $0 { return !focus.isEditable } else { return false } } }
            #expect(later, "nothing flowed from the Mac afterwards")
        }
    }

    @Test func anEventCaseThisBuildHasNoNameForIsSkippedAndTheNextEventIsHandled() async throws {
        try await withPairedMac { mac, session, log, _ in
            let (control, _) = try await bringUp(mac, session, log)

            control.send(json(#"{"teleported":{"sessionID":"00010203-0405-0607-0809-0A0B0C0D0E0F"}}"#, as: .agentEvent))
            control.send(json(#"{"teleported":{}}"#, as: .terminalEvent))
            control.send(.agentEvent, AgentEvent.closed(sessionID: WireSampleValues.id))
            control.send(.terminalEvent, TerminalEvent.closed(sessionID: WireSampleValues.id))

            let handled = await log.wait(within: 5) { !agentEvents($0).isEmpty && !terminalEvents($0).isEmpty }
            #expect(handled, "the events after the unknown ones never arrived: \(log.phases)")
            #expect(agentEvents(log) == [.closed(sessionID: WireSampleValues.id)])
            #expect(terminalEvents(log) == [.closed(sessionID: WireSampleValues.id)])
            #expect(session.phase == .ready, "\(log.phases)")
            #expect(log.failure == nil)
        }
    }

    @Test func aSessionInAStateThisBuildHasNoNameForIsLeftOutOfTheSnapshotAndTheOthersArrive() async throws {
        try await withPairedMac { mac, session, log, _ in
            let (control, _) = try await bringUp(mac, session, log)
            let known = WireSampleValues.agentSession
            let knownObject = try JSONSerialization.jsonObject(with: MessageCodec.encode(known))
            var hibernating = try #require(knownObject as? [String: Any])
            hibernating["state"] = "hibernating"

            control.send(Frame(kind: .agentEvent, payload: try JSONSerialization.data(withJSONObject: ["created": ["_0": hibernating]])))
            control.send(Frame(kind: .agentEvent, payload: try JSONSerialization.data(withJSONObject: ["snapshot": ["_0": [hibernating, knownObject]]])))

            let arrived = await log.wait(within: 5) { !agentEvents($0).isEmpty }
            #expect(arrived, "the snapshot never arrived: \(log.phases)")
            #expect(agentEvents(log) == [.snapshot([known])])
            #expect(session.phase == .ready, "\(log.phases)")
        }
    }

    /// The Mac's own session lives in the host app; this is the link it reads its frames from, the same type on both ends.
    @Test func theMacsEndOfTheLinkSkipsWhatItHasNoNameForAndStillHearsTheNextCommand() async throws {
        try await withPairedMac { mac, session, log, _ in
            let (control, _) = try await bringUp(mac, session, log)
            let macSide = AnsweringMac(control, answersPings: true)
            let connection = try #require(session.connection())
            let phone = try #require(connection.quic)
            let malformed = json(#"{"mouseDown":{}}"#, as: .command)

            phone.sendUnframed(wireFrame(rawKind: 0x7E, payload: Data("from a newer phone".utf8)), onStreamOf: .command)
            connection.send(json(#"{"teleport":{"to":"mars"}}"#, as: .command))
            connection.send(json(#"{"mouseDown":{"button":9}}"#, as: .command))
            connection.send(json(#"{"teleport":{}}"#, as: .terminalRequest))
            connection.send(json(#"{"teleport":{}}"#, as: .agentRequest))
            connection.send(malformed)
            session.send(.lockScreen)

            #expect(await waitUntil(within: 5) { macSide.commands.contains(.lockScreen) }, "the command after the unknown ones never arrived")
            let commands = macSide.frames(.command).map { String(decoding: $0.payload, as: UTF8.self) }
            #expect(!commands.contains { $0.contains("teleport") || $0.contains(#""button":9"#) }, "an unknown command reached the Mac's session: \(commands)")
            #expect(macSide.frames(.command).contains(malformed), "a malformed command has to reach the Mac's session, which refuses it as it always has")
            #expect(macSide.frames(.terminalRequest).isEmpty)
            #expect(macSide.frames(.agentRequest).isEmpty)

            let replyBefore = session.lock.withLock { session.liveness.lastReplyAt }
            session.sendPing()
            let answered = await waitUntil(within: 5) { (session.lock.withLock { session.liveness.lastReplyAt } ?? 0) > (replyBefore ?? 0) }
            #expect(answered, "the link did not survive what it skipped")
            #expect(session.phase == .ready, "\(log.phases)")
            #expect(log.failure == nil)
        }
    }
}
