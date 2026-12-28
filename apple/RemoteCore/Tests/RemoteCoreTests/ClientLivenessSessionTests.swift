import Foundation
import Testing

@testable import RemoteCore

extension ClientPairingTests.Reconnect {
    @Test("a Mac that answers every ping is reported its round trip and never shown stalled")
    func anAnsweringMacIsMeasuredAndNeverShownStalled() async throws {
        try await withPairedMac { mac, session, log, _ in
            let (control, _) = try await bringUp(mac, session, log)
            let macSide = AnsweringMac(control, answersPings: true)

            let measured = await log.wait(within: 8) { $0.latencies.count >= 2 }

            #expect(measured, "two pongs came to \(log.latencies.count) round trips")
            #expect(log.latencies.allSatisfy { $0 >= 0 && $0 < 1_000 }, "not loopback round trips: \(log.latencies)")
            #expect(!log.stalls.contains(true), "a Mac that answered was shown stalled: \(log.stalls)")
            #expect(session.phase == .ready, "\(log.phases)")
            #expect(macSide.frames(.ping).count >= 2)
        }
    }

    @Test("a Mac that goes quiet is shown stalled, and its next answer clears the stall without ending the session")
    func aQuietSpellShowsAStallThatTheNextAnswerClears() async throws {
        try await withPairedMac { mac, session, log, _ in
            let (control, _) = try await bringUp(mac, session, log)
            let macSide = AnsweringMac(control, answersPings: true)
            try #require(await log.wait(within: 8) { !$0.latencies.isEmpty }, "the Mac's first pong never arrived")
            #expect(log.stalls.isEmpty, "an answered session reported a stall: \(log.stalls)")

            macSide.answerPings(false)
            try #require(await log.wait(within: 5) { $0.stalls == [true] }, "a quiet Mac was not shown stalled: \(log.stalls)")

            macSide.answerPings(true)
            #expect(await log.wait(within: 4) { $0.stalls == [true, false] }, "the answer did not clear the stall: \(log.stalls)")
            #expect(session.phase == .ready, "\(log.phases)")
            #expect(log.failure == nil)
        }
    }
}
