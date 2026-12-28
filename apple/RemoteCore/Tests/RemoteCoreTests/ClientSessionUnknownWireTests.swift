import Foundation
import Testing

@testable import RemoteCore

private func agentEvents(_ log: SessionLog) -> [AgentEvent] {
    log.all.compactMap { if case .agent(let event) = $0 { return event } else { return nil } }
}

private func terminalEvents(_ log: SessionLog) -> [TerminalEvent] {
    log.all.compactMap { if case .terminal(let event) = $0 { return event } else { return nil } }
}

private func clipboards(_ log: SessionLog) -> [ClipboardPayload] {
    log.all.compactMap { if case .clipboard(let payload) = $0 { return payload } else { return nil } }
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

    @Test func aClipboardOfAKindThisBuildHasNoNameForIsIgnoredAndTheNextOneArrives() async throws {
        try await withPairedMac { mac, session, log, _ in
            let (control, _) = try await bringUp(mac, session, log)

            control.send(json(#"{"kind":"file","text":"not text at all"}"#, as: .clipboardContent))
            control.send(.clipboardContent, ClipboardPayload.text("copied"))

            let arrived = await log.wait(within: 5) { !clipboards($0).isEmpty }
            #expect(arrived, "the clipboard after the unknown one never arrived: \(log.phases)")
            #expect(clipboards(log) == [.text("copied")])
            #expect(session.phase == .ready, "\(log.phases)")
            #expect(log.failure == nil)
        }
    }

    /// The Mac's own session lives in the host app; this is the link it reads its frames from, the same type on both ends, and each frame is read here the one way that session reads it.
    @Test func theMacsEndIsHandedEachRequestOnceAndReadsWhatItHasNoNameForAsASkip() async throws {
        try await withPairedMac { mac, session, log, _ in
            let (control, _) = try await bringUp(mac, session, log)
            let macSide = AnsweringMac(control, answersPings: true)
            let connection = try #require(session.connection())
            let phone = try #require(connection.quic)
            let teleport = json(#"{"teleport":{"to":"mars"}}"#, as: .command)
            let ninthButton = json(#"{"mouseDown":{"button":9}}"#, as: .command)
            let malformed = json(#"{"mouseDown":{}}"#, as: .command)

            phone.sendUnframed(wireFrame(rawKind: 0x7E, payload: Data("from a newer phone".utf8)), onStreamOf: .command)
            connection.send(teleport)
            connection.send(ninthButton)
            connection.send(json(#"{"teleport":{}}"#, as: .terminalRequest))
            connection.send(json(#"{"teleport":{}}"#, as: .agentRequest))
            connection.send(malformed)
            session.send(.lockScreen)

            #expect(await waitUntil(within: 5) { macSide.commands.contains(.lockScreen) }, "the command after the unknown ones never arrived")
            let commands = macSide.frames(.command)
            #expect(commands.filter { $0 == teleport }.count == 1, "a command with an unknown case has to reach the Mac's session once, which skips it")
            #expect(commands.filter { $0 == ninthButton }.count == 1)
            #expect(commands.filter { $0 == malformed }.count == 1, "a malformed command has to reach the Mac's session, which refuses it as it always has")
            #expect(macSide.commands.filter { $0 == .lockScreen }.count == 1, "the known command was handed on more than once")
            // On streams of their own, so they are waited for apart from the commands.
            let requestsArrived = await waitUntil(within: 5) { !macSide.frames(.terminalRequest).isEmpty && !macSide.frames(.agentRequest).isEmpty }
            #expect(requestsArrived, "a request with an unknown case has to reach the Mac's session")
            #expect(macSide.frames(.terminalRequest).count == 1)
            #expect(macSide.frames(.agentRequest).count == 1)

            var skipped: [String] = []
            let read = try [teleport, ninthButton].map { frame in
                try MessageCodec.decodeIfKnown(RemoteCommand.self, from: frame.payload) { unknown in skipped.append(unknown.value) }
            }
            #expect(read == [nil, nil])
            #expect(skipped == ["teleport", "9"])
            #expect(throws: DecodingError.self) { try MessageCodec.decodeIfKnown(RemoteCommand.self, from: malformed.payload) }

            let replyBefore = session.lock.withLock { session.liveness.lastReplyAt }
            session.sendPing()
            let answered = await waitUntil(within: 5) { (session.lock.withLock { session.liveness.lastReplyAt } ?? 0) > (replyBefore ?? 0) }
            #expect(answered, "the link did not survive what it handed on")
            #expect(session.phase == .ready, "\(log.phases)")
            #expect(log.failure == nil)
        }
    }
}
