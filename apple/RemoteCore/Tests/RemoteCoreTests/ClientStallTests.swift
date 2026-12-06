import Foundation
import Testing

@testable import RemoteCore

extension ClientPairingTests.Reconnect {
    @Test("unanswered pings while pictures keep arriving do not show the link as stalled; once the pictures stop too, it does")
    func picturesArrivingKeepTheLinkAlive() async throws {
        try await withPairedMac { mac, session, log, _ in
            let (control, _) = try await bringUp(mac, session, log)
            // The scripted Mac never answers a ping, so only the pictures say the link works.
            let frame = EncodedVideoFrame(
                isKeyframe: true, pixelWidth: 64, pixelHeight: 64,
                presentationTime: VideoTimestamp(value: 0, timescale: 600),
                data: Data([0, 0, 0, 4, 0x65, 0x11, 0x22, 0x33])
            )
            for _ in 0..<35 {
                control.send(Frame(kind: .videoFrame, payload: frame.encoded()))
                try await Task.sleep(for: .milliseconds(100))
            }
            #expect(!log.stalls.contains(true), "a burst that delays pongs must not read as a dead link: \(log.stalls)")

            let stalledOnceQuiet = await log.wait(within: 3) { $0.stalls.contains(true) }
            #expect(stalledOnceQuiet, "with neither pongs nor pictures the link should read as stalled: \(log.stalls) \(log.phases)")
        }
    }

    @Test("a Mac that never answers a single ping is shown stalled and then ends the session")
    func aMacThatNeverAnswersEndsTheSession() async throws {
        try await withPairedMac { mac, session, log, _ in
            try await bringUp(mac, session, log)
            let stalled = await log.wait(within: 4) { $0.stalls.contains(true) }
            let failed = await log.wait(within: 8) { $0.failure != nil }
            #expect(stalled, "no stall shown: \(log.stalls)")
            #expect(failed, "the session stayed up with nothing answering: \(log.phases)")
        }
    }
}
