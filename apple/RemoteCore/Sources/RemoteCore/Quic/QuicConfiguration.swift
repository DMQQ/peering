import Foundation
import PeeringQuicFFI
import Security
import os

private let quicConfigurationLog = Logger(subsystem: "pl.dmq.peering", category: "quic")

/// The settings both ends of a Peering QUIC connection use, with this device's keychain identity as its TLS identity.
///
/// `@unchecked Sendable`: nothing changes once it is built, and `lock` keeps quiche's use of it to one connection at a time.
public final class QuicConfiguration: @unchecked Sendable {
    private let pointer: OpaquePointer
    /// quiche takes the configuration as exclusively its own while it makes a connection, and one configuration serves every dial of an identity.
    private let lock = NSLock()

    public static let applicationProtocol = "peering/\(ProtocolInfo.version)"

    public enum Failure: Error, LocalizedError {
        case privateKeyUnavailable
        case rejected

        public var errorDescription: String? {
            switch self {
            case .privateKeyUnavailable: "This device's key could not be read from the keychain."
            case .rejected: "This device's key or certificate could not be used for QUIC."
            }
        }
    }

    /// The one packet size, and the smallest QUIC allows (RFC 9000 section 14): a path that finished the handshake has carried packets this big, so no tunnel or VPN on it drops a full one. It is advertised too, which caps what an older peer sends.
    /// Trap: at 1350 a path that carried 1200 connected and then froze, and Tailscale split every full packet in two. quiche's size discovery was tried for the 150 bytes: it probes past the peer's limit and searches only a connection's first path.
    public static let udpPayload = 1200

    /// Exports the identity's private key to build the TLS context, so an owner that dials more than once asks ``SelfSignedIdentity/quicConfiguration()`` for the one already made.
    public convenience init(identity: SelfSignedIdentity) throws {
        try self.init(identity: identity, applicationProtocol: Self.applicationProtocol)
    }

    /// `applicationProtocol` differs from the shared one only in a test of two ends that disagree.
    init(identity: SelfSignedIdentity, applicationProtocol: String) throws {
        var key: SecKey?
        guard SecIdentityCopyPrivateKey(identity.secIdentity, &key) == errSecSuccess, let key,
              let external = SecKeyCopyExternalRepresentation(key, nil), let keyBytes = CFDataGetBytePtr(external)
        else { throw Failure.privateKeyUnavailable }
        let keyLength = CFDataGetLength(external)
        // The shim copies the key into the TLS context, so this copy is zeroed once it has. In place: bridged to `Data` and reset there, a copy was wiped and these bytes stayed.
        defer { memset_s(UnsafeMutableRawPointer(mutating: keyBytes), keyLength, 0, keyLength) }

        let made = identity.certificateDER.withUnsafeBytes { certificate in
            peering_quic_config_new(certificate.bindMemory(to: UInt8.self).baseAddress, certificate.count, keyBytes, keyLength)
        }
        guard let made else { throw Failure.rejected }
        pointer = made
        configure(applicationProtocol: applicationProtocol)
    }

    /// Runs `make`, which hands the configuration to `quiche_connect` or `quiche_accept`, with no other connection being made from it.
    func makeConnection(_ make: (OpaquePointer) -> OpaquePointer?) -> OpaquePointer? {
        lock.withLock { make(pointer) }
    }

    private func configure(applicationProtocol: String) {
        var alpn = Data([UInt8(applicationProtocol.utf8.count)])
        alpn.append(contentsOf: applicationProtocol.utf8)
        alpn.withUnsafeBytes { _ = quiche_config_set_application_protos(pointer, $0.bindMemory(to: UInt8.self).baseAddress, $0.count) }
        // Past the session's own silence limits, which know when the phone said it went to the background: at 15 s QUIC ended every session iOS froze, long before the 180 s a backgrounded phone is allowed.
        quiche_config_set_max_idle_timeout(pointer, UInt64(SessionSilenceLimits.backgrounded * 1000) + 10_000)
        quiche_config_set_max_recv_udp_payload_size(pointer, Self.udpPayload)
        quiche_config_set_max_send_udp_payload_size(pointer, Self.udpPayload)
        quiche_config_set_initial_max_data(pointer, 32 * 1024 * 1024)
        quiche_config_set_initial_max_stream_data_bidi_local(pointer, 4 * 1024 * 1024)
        quiche_config_set_initial_max_stream_data_bidi_remote(pointer, 4 * 1024 * 1024)
        quiche_config_set_initial_max_streams_bidi(pointer, 64)
        // Sessions use one unidirectional stream per class each way (``QuicStreamClass``); left at quiche's default of none, every stream frame is refused silently.
        quiche_config_set_initial_max_stream_data_uni(pointer, 4 * 1024 * 1024)
        quiche_config_set_initial_max_streams_uni(pointer, 16)
        // Every probe spends one of the peer's ids and a failed one keeps it until the path is dropped: at 4 (three spares) a phone on cellular spent them on two unreachable LAN candidates and the relay, and quiche refused to probe the punched address.
        quiche_config_set_active_connection_id_limit(pointer, 8)
        quiche_config_enable_dgram(pointer, true, 4096, 4096)
        // By name: the header's QUICHE_CC_BBR2 is 3, which this quiche does not know, so the call was refused and the loss-based default filled router queues (seconds of picture delay on a slow link, and no bandwidth figure for the bitrate governor).
        if quiche_config_set_cc_algorithm_name(pointer, "bbr2") != 0 {
            quicConfigurationLog.error("quiche refused the bbr2 congestion controller; the loss-based default is in use")
        }
    }

    deinit {
        quiche_config_free(pointer)
    }
}
