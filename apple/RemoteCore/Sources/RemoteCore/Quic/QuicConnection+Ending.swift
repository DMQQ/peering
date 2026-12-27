import Foundation
import PeeringQuicFFI

extension QuicConnection {
    /// Why a closed connection closed: which end ended it and with what.
    public enum Ending: Sendable, Equatable, CustomStringConvertible {
        /// Nothing arrived for the idle period, which means the path stopped carrying packets.
        case idleTimeout
        /// The peer closed it: its application when `isApplication`, otherwise its QUIC or TLS stack with a transport error code.
        case peer(isApplication: Bool, code: UInt64, reason: String)
        case local(isApplication: Bool, code: UInt64, reason: String)
        /// Closed with nothing recorded, as after a stateless reset or before the first packet.
        case unrecorded

        /// TLS's `no_application_protocol` alert (120) in QUIC's crypto error space (RFC 9001 section 4.8). The protocol version is part of the ALPN, so this is what an end on another version answers a dial with.
        static let noApplicationProtocol: UInt64 = 0x100 + 120

        /// The peer's TLS found no protocol in common: the two ends run different protocol versions.
        var isProtocolRefusal: Bool {
            if case .peer(isApplication: false, code: Self.noApplicationProtocol, reason: _) = self { return true }
            return false
        }

        /// In words for the log.
        public var description: String {
            switch self {
            case .idleTimeout: "idle timeout: nothing arrived for the idle period"
            case .peer(let isApplication, let code, let reason): "the peer closed it (\(isApplication ? "application" : "transport") code \(code)) \(reason)"
            case .local(let isApplication, let code, let reason): "this end closed it (\(isApplication ? "application" : "transport") code \(code)) \(reason)"
            case .unrecorded: "no reason recorded"
            }
        }
    }

    public var ending: Ending {
        lock.withLock {
            if quiche_conn_is_timed_out(connection) { return .idleTimeout }
            var isApplication = false
            var code: UInt64 = 0
            var reason: UnsafePointer<UInt8>?
            var length = 0
            let text = { reason.map { String(decoding: UnsafeBufferPointer(start: $0, count: length), as: UTF8.self) } ?? "" }
            if quiche_conn_peer_error(connection, &isApplication, &code, &reason, &length) {
                return .peer(isApplication: isApplication, code: code, reason: text())
            }
            if quiche_conn_local_error(connection, &isApplication, &code, &reason, &length) {
                return .local(isApplication: isApplication, code: code, reason: text())
            }
            return .unrecorded
        }
    }
}
