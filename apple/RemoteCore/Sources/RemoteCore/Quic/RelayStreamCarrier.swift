import Foundation
import Network

/// One TCP connection to the relay's control port carrying this end's QUIC packets, for a network
/// that blocks UDP to the relay. `@unchecked Sendable`: every property is touched only on `queue`,
/// the endpoint's, which is also where the connection reports.
final class RelayStreamCarrier: @unchecked Sendable {
    /// Bytes handed to TCP and not yet taken by the kernel. Past this a packet is dropped rather than
    /// queued: QUIC reads the drop as loss and slows down, while a queue would only grow the delay.
    private static let backlogLimit = 256 * 1024

    private let connection: NWConnection
    private var decoder = RelayStreamFrames.Decoder()
    private var backlog = 0
    private var failed = false
    var onPacket: ((Data) -> Void)?
    var onFailed: (() -> Void)?

    init?(route: QuicEndpoint.StreamRoute, token: Data, queue: DispatchQueue) {
        guard let port = NWEndpoint.Port(rawValue: route.port) else { return nil }
        connection = NWConnection(host: NWEndpoint.Host(route.host), port: port, using: relayTCPParameters())
        connection.stateUpdateHandler = { [weak self] state in
            switch state {
            case .failed, .waiting, .cancelled: self?.fail()
            default: break
            }
        }
        connection.start(queue: queue)
        connection.send(content: token, completion: .idempotent)
        receive()
    }

    func send(_ packet: Data) {
        guard !failed, backlog < Self.backlogLimit else { return }
        let frame = RelayStreamFrames.frame(packet)
        backlog += frame.count
        connection.send(content: frame, completion: .contentProcessed { [weak self] _ in self?.backlog -= frame.count })
    }

    func cancel() {
        failed = true
        connection.cancel()
    }

    private func receive() {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            if let data, !data.isEmpty {
                for packet in decoder.append(data) { onPacket?(packet) }
            }
            if isComplete || error != nil {
                fail()
                return
            }
            receive()
        }
    }

    private func fail() {
        guard !failed else { return }
        failed = true
        connection.cancel()
        onFailed?()
    }
}
