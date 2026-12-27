import Foundation
import Testing

@testable import RemoteCore

extension ClientPairingTests.Reconnect {
    @Test func aMacThatGoesSilentIsFailedWithoutAnyoneAsking() async throws {
        try await withPairedMac { mac, session, log, _ in
            let (control, _) = try await bringUp(mac, session, log)
            let silent = AnsweringMac(control, answersPings: false)
            let failed = await log.wait(within: ControlSilence.defaultLimit + 4) { $0.failure != nil }
            #expect(failed, "a Mac that answered no ping stayed connected: \(log.phases)")
            #expect(log.failure?.hasPrefix("The Mac stopped answering") == true)
            #expect(!silent.frames(.ping).isEmpty)
        }
    }

    /// A stream the Mac described. One it has not begun is a different wait, with no keyframe asked: see `ClientSessionTeardown`.
    @Test func aMacThatAnswersButWhoseDescribedStreamSendsNoPictureIsAskedForAKeyframeAndKeptConnected() async throws {
        try await withPairedMac { mac, session, log, _ in
            let (control, _) = try await bringUp(mac, session, log)
            let answering = AnsweringMac(control, answersPings: true)
            control.send(.videoConfig, VideoStreamConfig(sourceID: "display:1", codec: .h264, pixelWidth: 640, pixelHeight: 480, parameterSets: [Data([1, 2, 3]), Data([4, 5])]))
            let asked = await waitUntil(within: PictureWatchdog.silenceBeforeAsking + 4) { answering.commands.contains(.requestKeyframe) }
            #expect(asked, "no keyframe was asked for while the picture was missing: \(answering.commands)")
            #expect(session.phase == .ready, "a Mac that answered every ping was failed: \(log.phases)")
            #expect(log.failure == nil)
        }
    }

    @Test func aSessionWhoseNetworkLeftFailsAtOnceRatherThanWaitingOutAPing() async throws {
        try await withPairedMac { mac, session, log, _ in
            let (control, _) = try await bringUp(mac, session, log)
            let macSide = AnsweringMac(control, answersPings: true)
            session.abandonBecauseNetworkLeft()
            let failed = await log.wait(within: 1) { $0.failure != nil }
            #expect(failed, "the session waited although its network was gone")
            withExtendedLifetime(macSide) {}
        }
    }

    @Test func previewAnswersReachOnlyThePageThatAskedAndADroppedPageCancelsItsOwnFetch() async throws {
        try await withPairedMac { mac, session, log, _ in
            let (control, _) = try await bringUp(mac, session, log)
            let answering = AnsweringMac(control, answersPings: true)

            let first = session.fetchPreview(port: 3000, method: "GET", target: "/a", headers: [], body: nil)
            let second = session.fetchPreview(port: 3000, method: "GET", target: "/b", headers: [], body: nil)

            var requests: [PreviewProxyRequest] = []
            let deadline = Date().addingTimeInterval(5)
            while requests.count < 2, Date() < deadline {
                requests = answering.frames(.previewRequest).compactMap { frame in
                    guard case .fetch(let request) = try? MessageCodec.decode(PreviewProxyCommand.self, from: frame.payload) else { return nil }
                    return request
                }
                try await Task.sleep(for: .milliseconds(50))
            }
            let a = try #require(requests.first { $0.target == "/a" }, "the first fetch never reached the Mac")
            let b = try #require(requests.first { $0.target == "/b" }, "the second fetch never reached the Mac")
            #expect(a.id != b.id)

            // Answered in the opposite order to the asking.
            control.send(.previewEvent, PreviewProxyEvent.head(id: b.id, status: 404, headers: []))
            control.send(.previewEvent, PreviewProxyEvent.end(id: b.id, truncated: false))
            control.send(.previewEvent, PreviewProxyEvent.head(id: a.id, status: 200, headers: []))
            control.send(.previewEvent, PreviewProxyEvent.body(id: a.id, data: Data("hi".utf8)))
            control.send(.previewEvent, PreviewProxyEvent.end(id: a.id, truncated: false))

            var secondEvents: [PreviewProxyEvent] = []
            for await event in second { secondEvents.append(event) }
            #expect(secondEvents == [.head(id: b.id, status: 404, headers: []), .end(id: b.id, truncated: false)])

            var firstEvents: [PreviewProxyEvent] = []
            for await event in first { firstEvents.append(event) }
            #expect(firstEvents.map(\.requestID) == [a.id, a.id, a.id])

            var dropped: AsyncStream<PreviewProxyEvent>? = session.fetchPreview(port: 3000, method: "GET", target: "/c", headers: [], body: nil)
            let droppedID = try #require(await waitForFetch(target: "/c", on: answering)?.id, "the third fetch never reached the Mac")
            dropped = nil
            _ = dropped
            let cancelled = await waitUntil(within: 3) {
                answering.frames(.previewRequest).contains { frame in
                    (try? MessageCodec.decode(PreviewProxyCommand.self, from: frame.payload)) == .cancel(id: droppedID)
                }
            }
            #expect(cancelled, "dropping the page did not tell the Mac to stop its fetch")
        }
    }

    @Test func aPreviewAskedForWithNoSessionFailsAtOnceAsDisconnected() async throws {
        try await withPairedMac { _, session, _, _ in
            var events: [PreviewProxyEvent] = []
            for await event in session.fetchPreview(port: 3000, method: "GET", target: "/", headers: [], body: nil) {
                events.append(event)
            }
            #expect(events == [.failure(id: 0, reason: .disconnected)])
        }
    }

    @Test func aLANSessionHasNoRelayAllowanceToAskAbout() async throws {
        try await withPairedMac { mac, session, log, _ in
            try await bringUp(mac, session, log)
            #expect(await session.askRelayRemaining() == nil)
        }
    }
}

private func waitForFetch(target: String, on mac: AnsweringMac) async -> PreviewProxyRequest? {
    let deadline = Date().addingTimeInterval(5)
    while Date() < deadline {
        let found = mac.frames(.previewRequest).lazy.compactMap { frame -> PreviewProxyRequest? in
            guard case .fetch(let request) = try? MessageCodec.decode(PreviewProxyCommand.self, from: frame.payload) else { return nil }
            return request
        }.first { $0.target == target }
        if let found { return found }
        try? await Task.sleep(for: .milliseconds(50))
    }
    return nil
}
