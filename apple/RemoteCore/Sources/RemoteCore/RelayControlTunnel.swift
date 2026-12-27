import Foundation
import Network

public enum RelayTunnelError: LocalizedError, Sendable, Equatable {
    case invalidPort(UInt16)
    case transport(String)

    public var errorDescription: String? {
        switch self {
        case .invalidPort(let port): return "The relay supplied an invalid control port: \(port)."
        case .transport(let message): return "The relay control tunnel failed: \(message)"
        }
    }
}

/// TCP parameters for every socket on the relay path, with Nagle disabled.
/// `NWParameters.tcp` cannot express `noDelay`, and Nagle delays each buffered write of the 60 Hz command stream by a round trip. Every relay socket goes through here.
func relayTCPParameters() -> NWParameters {
    let tcp = NWProtocolTCP.Options()
    tcp.noDelay = true
    // Without it a relay that never answers the SYN holds the leg for the system default, over a minute.
    tcp.connectionTimeout = 10
    return NWParameters(tls: nil, tcp: tcp)
}

/// Copies a relay socket to a local TCP endpoint. The host points this at its existing TLS
/// listener, which preserves the server role even though its internet socket is outbound.
public final class RelayControlBridge: @unchecked Sendable {
    private let splice: ControlPipeSplice
    /// Shared with the lane built for this connection. See ``StreamLaneLink``.
    public let streamLink = StreamLaneLink()

    public init(
        session: RelaySession,
        localPort: UInt16,
        onClose: (@Sendable () -> Void)? = nil
    ) throws {
        guard let port = NWEndpoint.Port(rawValue: localPort) else {
            throw RelayTunnelError.invalidPort(localPort)
        }
        let local = NWConnection(to: .hostPort(host: "127.0.0.1", port: port), using: relayTCPParameters())
        splice = try ControlPipeSplice(
            local: local,
            relayHost: session.controlHost,
            relayPort: session.controlPort,
            token: session.controlToken,
            queue: DispatchQueue(label: "pl.dmq.peering.relay.host-tunnel"),
            onStop: onClose
        )
    }

    public func attachDirect(send: @escaping @Sendable (Data) -> Void, isLive: @escaping @Sendable () -> Bool) {
        splice.attachDirect(send: send, isLive: isLive)
    }

    public func receiveDirect(_ bytes: Data) { splice.receiveDirect(bytes) }

    public func start() { splice.start() }
    public func cancel() { splice.cancel() }

    /// The source port of the loopback connection this bridge made, once it is up; the host matches it against the connection it accepts.
    public var localSourcePort: UInt16? { splice.localSourcePort }
}
