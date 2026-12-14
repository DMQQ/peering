import Foundation
import Testing

@testable import RemoteCore

extension ClientPairingTests.Reconnect {
    @Test("pictures hide a short run of unanswered pings, and past three seconds the link shows as stalled though they keep arriving")
    func picturesHideOnlyAShortPongGap() async throws {
        try await withPairedMac { mac, session, log, _ in
            let (control, _) = try await bringUp(mac, session, log)
            // The scripted Mac never answers a ping, so only the pictures say the link works.
            let frame = EncodedVideoFrame(
                isKeyframe: true, pixelWidth: 64, pixelHeight: 64,
                presentationTime: VideoTimestamp(value: 0, timescale: 600),
                data: Data([0, 0, 0, 4, 0x65, 0x11, 0x22, 0x33])
            )
            // 1.2 s, well short of the 3 s threshold: 2 s of sleeps overran it on a loaded CI runner.
            for _ in 0..<12 {
                control.send(Frame(kind: .videoFrame, payload: frame.encoded()))
                try await Task.sleep(for: .milliseconds(100))
            }
            #expect(!log.stalls.contains(true), "a burst that delays pongs must not read as a dead link: \(log.stalls)")

            for _ in 0..<30 {
                control.send(Frame(kind: .videoFrame, payload: frame.encoded()))
                try await Task.sleep(for: .milliseconds(100))
            }
            // Taps ride the control channel, so a moving picture with no pong for this long must not look healthy.
            #expect(log.stalls.contains(true), "pictures kept the stall hidden past three seconds: \(log.stalls) \(log.phases)")
        }
    }

    @Test("a Mac that never answers a single ping is shown stalled and then ends the session")
    func aMacThatNeverAnswersEndsTheSession() async throws {
        try await withPairedMac { mac, session, log, _ in
            try await bringUp(mac, session, log)
            // A session not yet answered even once is given ControlSilence.firstAnswerGrace (4 s) before it reads as stale.
            let stalled = await log.wait(within: 5.5) { $0.stalls.contains(true) }
            let failed = await log.wait(within: 8) { $0.failure != nil }
            #expect(stalled, "no stall shown: \(log.stalls)")
            #expect(failed, "the session stayed up with nothing answering: \(log.phases)")
        }
    }
}
