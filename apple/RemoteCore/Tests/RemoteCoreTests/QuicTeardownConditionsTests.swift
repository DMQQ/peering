import Foundation
import Testing

@testable import RemoteCore

extension ClientPairingTests.QuicConditionsTests {
    @Test("the Mac stopping its listener tells a connected phone at once, not at the idle timeout")
    func listenerCancelReachesThePhone() async throws {
        try await withTestEnds { client, mac in
            let listener = try QuicListener(port: 0, configuration: QuicConfiguration(identity: mac), label: "test.listener")
            listener.onLink = { link, _ in link.onFrame = { [weak link] frame in link?.send(frame) } }
            let phone = try QuicFrameLink.dial(QuicAddress(host: "127.0.0.1", port: listener.localPort)!, relay: nil, configuration: QuicConfiguration(identity: client), label: "test.phone")
            defer { phone.close() }
            let received = Received()
            phone.onFrame = { received.add($0) }
            let closed = Counter()
            phone.onClose = { _ in closed.add() }
            let hello = Frame(kind: .command, payload: Data("hello".utf8))
            phone.send(hello)
            try #require(await received.wait { $0.contains(hello) })

            listener.cancel()
            let heard = await Arrivals().wait(seconds: 3) { _ in closed.value == 1 }
            #expect(heard, "the phone was not told the Mac closed")
        }
    }

    @Test("closing on a slow, capped link still delivers the last frame and the close")
    func closeOnASlowLinkDeliversTheLastFrame() async throws {
        try await withTestEnds { client, mac in
            let slow = LinkConditions(delay: .milliseconds(150), bandwidthKbps: 500, bufferDuration: .milliseconds(400))
            let bench = try BenchForTeardown(client: client, mac: mac, conditions: slow)
            defer { bench.relay.stop(); bench.mac.close() }
            let macClosed = Counter()
            bench.mac.onClose = { _ in macClosed.add() }
            try #require(await bench.establish())
            for _ in 0..<4 { bench.phone.send(Frame(kind: .clipboardContent, payload: Data(repeating: 0x33, count: 20_000))) }
            let last = Frame(kind: .command, payload: Data("forget my push token".utf8))
            bench.phone.send(last)
            bench.phone.close(reason: "disconnect")
            #expect(await bench.atMac.wait(seconds: 6) { $0.contains { $0.frame == last } }, "the last frame was lost in the close")
            #expect(await Arrivals().wait(seconds: 6) { _ in macClosed.value == 1 }, "the Mac never heard the close")
        }
    }

    @Test("closing a link tells every send still waiting, and reports the close locally")
    func localCloseFailsWaitingSends() async throws {
        try await withTestEnds { client, mac in
            let bench = try BenchForTeardown(client: client, mac: mac, conditions: LinkConditions(delay: .milliseconds(50), bandwidthKbps: 500))
            defer { bench.relay.stop(); bench.mac.close() }
            try #require(await bench.establish())
            let answered = Counter()
            let closed = Counter()
            bench.phone.onClose = { _ in closed.add() }
            for _ in 0..<30 {
                bench.phone.send(Frame(kind: .terminalRequest, payload: Data(repeating: 0x44, count: 60_000))) { _ in answered.add() }
            }
            bench.phone.close()
            // A close first drains for up to `closeDrainLimit`; 1.8 MB cannot cross 500 kbps in that, so the rest must be failed.
            #expect(await Arrivals().wait(seconds: 5) { _ in answered.value == 30 }, "\(30 - answered.value) of 30 sends never heard back")
            #expect(await Arrivals().wait(seconds: 1) { _ in closed.value == 1 }, "a local close never fired onClose")
        }
    }

    @Test("sound queued during a 3 second blackout is not played seconds late when the link returns")
    func blackoutDoesNotReplayStaleSound() async throws {
        try await withTestEnds { client, mac in
            let bench = try BenchForTeardown(client: client, mac: mac, conditions: LinkConditions(delay: .milliseconds(10)))
            defer { bench.relay.stop(); bench.mac.close(); bench.phone.close() }
            try #require(await bench.establish())
            bench.relay.setBlackout(true)
            for index in 0..<150 {
                bench.mac.send(Frame(kind: .audioFrame, payload: Data("stale \(index)".utf8) + Data(repeating: 0, count: 400)))
                try await Task.sleep(for: .milliseconds(20))
            }
            bench.relay.setBlackout(false)
            let fresh = Frame(kind: .audioFrame, payload: Data("fresh".utf8))
            bench.mac.send(fresh)
            _ = await bench.atPhone.wait(seconds: 3) { $0.contains { $0.frame == fresh } }
            let stale = bench.atPhone.frames(.audioFrame).filter { $0.payload.starts(with: Data("stale".utf8)) }.count
            #expect(stale < 25, "\(stale) of 150 blackout-era sound frames were delivered late (\(stale * 20) ms of old audio)")
        }
    }
}
