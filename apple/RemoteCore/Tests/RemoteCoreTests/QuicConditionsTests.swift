import Foundation
import Testing

@testable import RemoteCore

/// The phone and the Mac as two real ``QuicFrameLink``s on loopback sockets, joined through ``ImpairedRelay``: the whole transport from one end's `send` to the other's `onFrame`, under the conditions a real network brings.
/// Set `PEERING_NETBENCH=1` to print the measured round trips.
final class BenchForTeardown {
    let relay: ImpairedRelay
    let mac: QuicFrameLink
    let phone: QuicFrameLink
    let atPhone = Arrivals()
    let atMac = Arrivals()

    init(client: SelfSignedIdentity, mac macIdentity: SelfSignedIdentity, conditions: LinkConditions = .init()) throws {
        relay = try ImpairedRelay()
        relay.set(conditions)
        mac = try QuicFrameLink.listen(port: 0, relay: .init(address: relay.address, token: TokenRelay.token(1)), configuration: QuicConfiguration(identity: macIdentity), label: "bench.mac")
        phone = try QuicFrameLink.dial(relay.address, relay: .init(address: relay.address, token: TokenRelay.token(0)), configuration: QuicConfiguration(identity: client), label: "bench.phone")
        let atMac = atMac
        // The Mac answers pings and commands as the real host does; pictures and bulk only arrive.
        mac.onFrame = { [weak mac] frame in
            atMac.add(frame)
            if frame.kind == .ping { mac?.send(Frame(kind: .pong, payload: frame.payload)) }
            if frame.kind == .command { mac?.send(Frame(kind: .notice, payload: frame.payload)) }
        }
        let atPhone = atPhone
        phone.onFrame = { atPhone.add($0) }
    }

    func close() {
        phone.close()
        mac.close()
        relay.stop()
    }

    /// Sends `count` pings `gap` apart and returns each one's round trip; a ping that never came back is missing from the result.
    func roundTrips(count: Int, gap: Duration, within seconds: Double) async -> [Duration] {
        var sentAt: [String: ContinuousClock.Instant] = [:]
        for index in 0..<count {
            let tag = "rtt-\(index)-\(UUID().uuidString.prefix(6))"
            sentAt[tag] = .now
            phone.send(Frame(kind: .ping, payload: Data(tag.utf8)))
            try? await Task.sleep(for: gap)
        }
        _ = await atPhone.wait(seconds: seconds) { arrivals in
            sentAt.keys.allSatisfy { tag in arrivals.contains { $0.frame.kind == .pong && $0.frame.payload == Data(tag.utf8) } }
        }
        return atPhone.snapshot().compactMap { arrival in
            guard arrival.frame.kind == .pong, let tag = String(data: arrival.frame.payload, encoding: .utf8), let sent = sentAt[tag] else { return nil }
            return arrival.at - sent
        }
    }

    func establish() async -> Bool {
        let hello = Frame(kind: .command, payload: Data("hello".utf8))
        phone.send(hello)
        return await atPhone.wait(seconds: 15) { $0.contains { $0.frame.payload == hello.payload } }
    }
}

final class Arrivals: @unchecked Sendable {
    struct Arrival { let frame: Frame; let at: ContinuousClock.Instant }
    private let lock = NSLock()
    private var arrivals: [Arrival] = []

    func add(_ frame: Frame) { lock.withLock { arrivals.append(Arrival(frame: frame, at: .now)) } }
    func snapshot() -> [Arrival] { lock.withLock { arrivals } }
    func frames(_ kind: MessageKind) -> [Frame] { snapshot().map(\.frame).filter { $0.kind == kind } }

    func wait(seconds: Double, until condition: ([Arrival]) -> Bool) async -> Bool {
        let deadline = ContinuousClock.now + .milliseconds(Int(seconds * 1000))
        while ContinuousClock.now < deadline {
            if lock.withLock({ condition(arrivals) }) { return true }
            try? await Task.sleep(for: .milliseconds(10))
        }
        return lock.withLock { condition(arrivals) }
    }
}

private func percentile(_ values: [Duration], _ fraction: Double) -> Duration {
    guard !values.isEmpty else { return .seconds(999) }
    let sorted = values.sorted()
    return sorted[min(sorted.count - 1, Int(Double(sorted.count - 1) * fraction))]
}

private func report(_ name: String, _ values: [Duration], _ relay: ImpairedRelay) {
    guard ProcessInfo.processInfo.environment["PEERING_NETBENCH"] != nil else { return }
    let ms = { (d: Duration) in Int(d / .milliseconds(1)) }
    FileHandle.standardError.write(Data("NETBENCH \(name): n=\(values.count) p50=\(ms(percentile(values, 0.5)))ms p90=\(ms(percentile(values, 0.9)))ms max=\(ms(percentile(values, 1)))ms forwarded=\(relay.forwarded) dropped=\(relay.dropped)\n".utf8))
}

private func terminalLines(_ count: Int) -> [Frame] {
    (0..<count).map { Frame(kind: .terminalEvent, payload: Data("line \($0)".utf8)) }
}

private func bulkChunk(_ fill: UInt8) -> Data {
    Data(#"{"writeChunk":{"bytes":""#.utf8) + Data(repeating: fill, count: 60_000) + Data(#""}}"#.utf8)
}

extension ClientPairingTests {
    /// Nested so the parent's `.serialized` covers the Keychain keys these mint; serialized also because each one times a real network.
    @Suite("The phone and the Mac through the relay, under network conditions", .serialized)
    struct QuicConditionsTests {
        private func withBench(_ conditions: LinkConditions = .init(), _ body: (BenchForTeardown) async throws -> Void) async throws {
            try await withTestEnds { client, mac in
                let bench = try BenchForTeardown(client: client, mac: mac, conditions: conditions)
                defer { bench.close() }
                try #require(await bench.establish(), "the session never came up")
                try await body(bench)
            }
        }

        @Test("a clean relay: pings come straight back, stream frames arrive whole and in order, a bulk transfer completes")
        func cleanRelay() async throws {
            try await withBench { bench in
                let trips = await bench.roundTrips(count: 20, gap: .milliseconds(20), within: 5)
                report("clean", trips, bench.relay)
                #expect(trips.count == 20)
                #expect(percentile(trips, 0.9) < .milliseconds(100))

                let lines = terminalLines(200)
                for line in lines { bench.phone.send(line) }
                let done = Counter()
                for _ in 0..<30 { bench.phone.send(Frame(kind: .terminalRequest, payload: bulkChunk(0x41))) { _ in done.add() } }
                #expect(await bench.atMac.wait(seconds: 10) { arrivals in arrivals.filter { $0.frame.kind == .terminalRequest }.count == 30 })
                #expect(bench.atMac.frames(.terminalEvent) == lines)
                #expect(done.value == 30)
            }
        }

        @Test("a long, jittery path (150 ms each way, 20 ms jitter): the handshake completes and round trips track the path, not a queue")
        func longJitteryPath() async throws {
            try await withBench(LinkConditions(delay: .milliseconds(150), jitter: .milliseconds(20))) { bench in
                let trips = await bench.roundTrips(count: 15, gap: .milliseconds(100), within: 10)
                report("long-jittery", trips, bench.relay)
                #expect(trips.count == 15)
                #expect(percentile(trips, 0.5) >= .milliseconds(300))
                #expect(percentile(trips, 0.9) < .milliseconds(500))
            }
        }

        @Test("5% loss on a 25 ms path: every stream frame arrives in order and a 1.8 MB transfer completes")
        func moderateLoss() async throws {
            try await withBench(LinkConditions(delay: .milliseconds(25), loss: 0.05)) { bench in
                let lines = terminalLines(200)
                for line in lines { bench.phone.send(line) }
                for _ in 0..<30 { bench.phone.send(Frame(kind: .terminalRequest, payload: bulkChunk(0x42))) }
                #expect(await bench.atMac.wait(seconds: 30) { arrivals in arrivals.filter { $0.frame.kind == .terminalRequest }.count == 30 })
                #expect(bench.atMac.frames(.terminalEvent) == lines)
                let trips = await bench.roundTrips(count: 20, gap: .milliseconds(50), within: 10)
                report("loss-5", trips, bench.relay)
                #expect(trips.count == 20)
            }
        }

        @Test("20% loss: commands still all arrive, in order, and are answered")
        func heavyLoss() async throws {
            try await withBench(LinkConditions(delay: .milliseconds(20), loss: 0.20)) { bench in
                let commands = (0..<30).map { Frame(kind: .command, payload: Data("tap \($0)".utf8)) }
                for command in commands { bench.phone.send(command) }
                #expect(await bench.atPhone.wait(seconds: 30) { $0.filter { $0.frame.kind == .notice }.count >= 31 })
                #expect(Array(bench.atMac.frames(.command).dropFirst()) == commands)
            }
        }

        @Test("heavy reordering (30% of packets overtaken): stream frames are put back in order")
        func reordering() async throws {
            try await withBench(LinkConditions(delay: .milliseconds(10), reorder: 0.3)) { bench in
                let lines = terminalLines(300)
                for line in lines { bench.phone.send(line) }
                #expect(await bench.atMac.wait(seconds: 15) { $0.filter { $0.frame.kind == .terminalEvent }.count == 300 })
                #expect(bench.atMac.frames(.terminalEvent) == lines)
            }
        }

        @Test("a 3 Mbps bottleneck flooded with 19 Mbps of pictures: pings still come back within the bottleneck's buffer")
        func picturesFloodABottleneck() async throws {
            try await withBench(LinkConditions(delay: .milliseconds(15), bandwidthKbps: 3_000, bufferDuration: .milliseconds(150))) { bench in
                let macLink = bench.mac
                let flooding = Task {
                    let picture = Frame(kind: .videoFrame, payload: Data(repeating: 0x55, count: 40_000))
                    while !Task.isCancelled {
                        macLink.send(picture)
                        try? await Task.sleep(for: .milliseconds(16))
                    }
                }
                defer { flooding.cancel() }
                try await Task.sleep(for: .seconds(1))
                let trips = await bench.roundTrips(count: 25, gap: .milliseconds(100), within: 10)
                report("bottleneck-flood", trips, bench.relay)
                #expect(trips.count == 25, "pings lost under the flood")
                // Base 30 ms plus a full 150 ms buffer in the Mac-to-phone direction, with margin.
                #expect(percentile(trips, 0.9) < .milliseconds(400))
                #expect(!bench.atPhone.frames(.videoFrame).isEmpty)
            }
        }

        @Test("a 3 second blackout: the session survives and what was sent during it arrives afterwards")
        func blackout() async throws {
            try await withBench(LinkConditions(delay: .milliseconds(10))) { bench in
                let closed = Counter()
                bench.phone.onClose = { _ in closed.add() }
                bench.relay.setBlackout(true)
                let during = (0..<10).map { Frame(kind: .command, payload: Data("during \($0)".utf8)) }
                for command in during { bench.phone.send(command) }
                try await Task.sleep(for: .seconds(3))
                bench.relay.setBlackout(false)
                #expect(await bench.atMac.wait(seconds: 10) { arrivals in during.allSatisfy { command in arrivals.contains { $0.frame == command } } })
                let trips = await bench.roundTrips(count: 5, gap: .milliseconds(50), within: 5)
                #expect(trips.count == 5)
                #expect(closed.value == 0)
            }
        }

        @Test("the phone's NAT rebinds so the relay sends to a dead address: the phone's next packet repairs the route and the Mac's frames get through")
        func natRebinding() async throws {
            try await withBench { bench in
                bench.relay.stalePhoneAddress()
                let fromMac = Frame(kind: .terminalEvent, payload: Data("sent into the stale mapping".utf8))
                bench.mac.send(fromMac)
                let trips = await bench.roundTrips(count: 5, gap: .milliseconds(20), within: 5)
                #expect(trips.count == 5)
                #expect(await bench.atPhone.wait(seconds: 5) { $0.contains { $0.frame == fromMac } })
            }
        }

        @Test("the relay goes dark for good: the session moves to the direct path and carries on")
        func relayDiesThenDirectRescues() async throws {
            try await withBench(LinkConditions(delay: .milliseconds(10))) { bench in
                let events = PathEvents()
                bench.phone.onPathEvent = { events.add($0) }
                let macPort = try #require(bench.mac.localPort)
                let direct = try #require(QuicAddress(host: "127.0.0.1", port: macPort))
                bench.relay.setBlackout(true)
                bench.phone.onPath { context in
                    guard let context else { return }
                    context.connection.probePath(local: context.local, peer: direct)
                }
                #expect(await events.wait(seconds: 10) { $0.contains { if case .validated(_, direct) = $0 { true } else { false } } })
                bench.phone.onPath { context in
                    guard let context else { return }
                    context.connection.migrate(local: context.local, peer: direct)
                }
                let trips = await bench.roundTrips(count: 5, gap: .milliseconds(20), within: 10)
                #expect(trips.count == 5)
            }
        }

        @Test("a congested campus link (80 ms, 2% loss, 1 Mbps) under a picture flood: commands still get through in order and the session holds")
        func congestedLossyLink() async throws {
            let campus = LinkConditions(delay: .milliseconds(80), jitter: .milliseconds(15), loss: 0.02, bandwidthKbps: 1_000, bufferDuration: .milliseconds(300))
            try await withBench(campus) { bench in
                let closed = Counter()
                bench.phone.onClose = { _ in closed.add() }
                let macLink = bench.mac
                let flooding = Task {
                    let picture = Frame(kind: .videoFrame, payload: Data(repeating: 0x66, count: 30_000))
                    while !Task.isCancelled {
                        macLink.send(picture)
                        try? await Task.sleep(for: .milliseconds(33))
                    }
                }
                defer { flooding.cancel() }
                let commands = (0..<20).map { Frame(kind: .command, payload: Data("swipe \($0)".utf8)) }
                for command in commands {
                    bench.phone.send(command)
                    try await Task.sleep(for: .milliseconds(100))
                }
                #expect(await bench.atPhone.wait(seconds: 20) { $0.filter { $0.frame.kind == .notice }.count >= 21 })
                #expect(Array(bench.atMac.frames(.command).dropFirst()) == commands)
                let trips = await bench.roundTrips(count: 10, gap: .milliseconds(200), within: 15)
                report("campus-flood", trips, bench.relay)
                #expect(trips.count == 10)
                #expect(percentile(trips, 0.9) < .milliseconds(1_000))
                #expect(closed.value == 0)
            }
        }
    }
}
