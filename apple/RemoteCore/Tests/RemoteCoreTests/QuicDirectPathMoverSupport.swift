import Foundation
import Testing

@testable import RemoteCore

/// What the relay's signalling says when the mover asks where the Mac is.
final class LoopbackPeerAnswer: RelayPeerLink, @unchecked Sendable {
    enum Answer: Sendable {
        case peer(host: String, port: UInt16)
        case notHeardYet
        case dropped
    }

    struct Dropped: Error {}

    private let answer: Answer
    init(_ answer: Answer) { self.answer = answer }

    func send(_ message: RelayClientMessage) async throws {}

    func receive() async throws -> RelayServerMessage {
        switch answer {
        case .peer(let host, let port): .peerAddress(RelayPeerAddress(host: host, port: port))
        case .notHeardYet: .error(code: "peerAddressUnknown", message: "")
        case .dropped: throw Dropped()
        }
    }

    func cancel() {}
}

/// What a mover told its owner, in order.
final class LoopbackMoverChanges: @unchecked Sendable {
    private let lock = NSLock()
    private var changes: [QuicDirectPath.Change] = []

    var all: [QuicDirectPath.Change] { lock.withLock { changes } }
    func add(_ change: QuicDirectPath.Change) { lock.withLock { changes.append(change) } }

    func wait(seconds: Double = 8, until condition: ([QuicDirectPath.Change]) -> Bool) async -> Bool {
        await loopbackEventually(seconds: seconds) { condition(all) }
    }
}

/// A phone connected to a Mac's listener over loopback, with a socket of the test's standing in as its relay: a mover can run on the phone's link, ask a scripted relay where the Mac is, and be told `::1` and the listener's port, a second address of the same listener.
struct LoopbackMoverRig {
    let listener: QuicListener
    let phone: QuicFrameLink
    let relay: LoopbackSpy
    let macAddress: QuicAddress
    let token = Data(repeating: 0xC, count: 16)

    static func make(_ client: SelfSignedIdentity, _ mac: SelfSignedIdentity) async throws -> LoopbackMoverRig {
        let relay = try LoopbackSpy()
        let listener = try QuicListener(port: 0, configuration: QuicConfiguration(identity: mac), label: "test.listener")
        listener.onLink = { link, _ in link.onFrame = { [weak link] frame in link?.send(frame) } }
        guard let lan = QuicAddress(host: "127.0.0.1", port: listener.localPort), let other = QuicAddress(host: "::1", port: listener.localPort) else {
            throw TestSetupError("no loopback addresses")
        }
        let phone = try QuicFrameLink.dial(lan, relay: nil, configuration: QuicConfiguration(identity: client), label: "test.phone")
        let received = Received()
        phone.onFrame = { received.add($0) }
        let hello = Frame(kind: .command, payload: Data("hello".utf8))
        phone.send(hello)
        guard await received.wait(until: { $0.contains(hello) }) else { throw TestSetupError("the phone never reached the listener") }
        let rig = LoopbackMoverRig(listener: listener, phone: phone, relay: relay, macAddress: other)
        phone.useRelay(.init(address: relay.address, token: rig.token))
        guard relay.receive() != nil else { throw TestSetupError("the relay was never bound") }
        return rig
    }

    func mover(
        _ answer: LoopbackPeerAnswer.Answer, role: QuicDirectPathPolicy.Role = .dialer, startsOnRelay: Bool = true,
        restarts: @escaping @Sendable () -> Int = { 0 }, changes: LoopbackMoverChanges
    ) -> QuicDirectPath {
        QuicDirectPath(
            link: phone, relay: relay.address, role: role, videoToken: token, startsOnRelay: startsOnRelay,
            peerLookup: RelayPeerLookup(open: { LoopbackPeerAnswer(answer) }), restarts: restarts, onChange: { changes.add($0) }
        )
    }

    func close() {
        phone.close()
        listener.cancel()
        relay.close()
    }
}
