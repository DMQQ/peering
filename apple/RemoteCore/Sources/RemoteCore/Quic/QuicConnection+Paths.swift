import Foundation
import PeeringQuicFFI

/// Connection ids and paths: what lets one connection move between the relay, the LAN and a punched address.
extension QuicConnection {
    public enum PathEvent: Sendable, Equatable {
        case validated(local: QuicAddress, peer: QuicAddress)
        case failedValidation(local: QuicAddress, peer: QuicAddress)
        case peerMigrated(local: QuicAddress, peer: QuicAddress)
        case closed(local: QuicAddress, peer: QuicAddress)
    }

    /// Gives the peer spare connection ids, so either end can move to a new path: quiche refuses to probe one without a fresh id (`OutOfIdentifiers`). Each one is added to ``sourceIDs``, which a listener routes by, and ids the peer has retired are dropped from it.
    /// Cheap when there is nothing to do, so it runs on every activity: a peer retiring an id raises no path event here.
    public func issueSpareConnectionIDs() {
        lock.withLock {
            var retired: UnsafePointer<UInt8>?
            var retiredLength = 0
            while quiche_conn_retired_scid_next(connection, &retired, &retiredLength), let retired {
                let id = Data(bytes: retired, count: retiredLength)
                _sourceIDs.removeAll { $0 == id }
            }
            guard quiche_conn_is_established(connection) else { return }
            while quiche_conn_scids_left(connection) > 0 {
                let id = Self.randomConnectionID()
                let resetToken = Self.randomConnectionID()
                var sequence: UInt64 = 0
                let issued = id.withUnsafeBytes { idBytes in
                    resetToken.withUnsafeBytes { tokenBytes in
                        quiche_conn_new_scid(
                            connection,
                            idBytes.bindMemory(to: UInt8.self).baseAddress, idBytes.count,
                            tokenBytes.bindMemory(to: UInt8.self).baseAddress, false, &sequence
                        ) >= 0
                    }
                }
                guard issued else { break }
                _sourceIDs.append(id)
            }
        }
    }

    /// The peer's ids this end can still spend on a new path.
    public var spareDestinationIDs: Int {
        lock.withLock { quiche_conn_available_dcids(connection) }
    }

    /// Starts validating another path. False when quiche refuses (no spare id yet, or the path exists).
    @discardableResult
    public func probePath(local: QuicAddress, peer: QuicAddress) -> Bool {
        lock.withLock {
            var sequence: UInt64 = 0
            return local.withSockaddr { localPointer, localLength in
                peer.withSockaddr { peerPointer, peerLength in
                    quiche_conn_probe_path(connection, localPointer, localLength, peerPointer, peerLength, &sequence) == 0
                }
            }
        }
    }

    /// Moves sending to a validated path.
    @discardableResult
    public func migrate(local: QuicAddress, peer: QuicAddress) -> Bool {
        lock.withLock {
            var sequence: UInt64 = 0
            let moved = local.withSockaddr { localPointer, localLength in
                peer.withSockaddr { peerPointer, peerLength in
                    quiche_conn_migrate(connection, localPointer, localLength, peerPointer, peerLength, &sequence) == 0
                }
            }
            // An ack-eliciting packet on the new path at once: the peer's acknowledgement shows within one round trip what the switch lost, instead of after a retransmit timeout.
            if moved { _ = quiche_conn_send_ack_eliciting(connection) }
            return moved
        }
    }

    /// Queues a packet that asks the peer for an acknowledgement and carries nothing else, so no message reaches the other end's code.
    public func sendAckEliciting() {
        lock.withLock { _ = quiche_conn_send_ack_eliciting(connection) }
    }

    /// quiche's counters for the whole connection, for a log line when the control channel goes quiet.
    public var transferSummary: String {
        lock.withLock {
            var stats = quiche_stats()
            quiche_conn_stats(connection, &stats)
            return "packets in \(stats.recv), out \(stats.sent), lost \(stats.lost) (\(stats.spurious_lost) spurious), "
                + "resent \(stats.retrans) with \(stats.stream_retrans_bytes) B of stream data, "
                + "datagrams in \(stats.dgram_recv), out \(stats.dgram_sent), paths \(stats.paths_count)"
        }
    }

    public func isPathValidated(local: QuicAddress, peer: QuicAddress) -> Bool {
        lock.withLock {
            local.withSockaddr { localPointer, localLength in
                peer.withSockaddr { peerPointer, peerLength in
                    quiche_conn_is_path_validated(connection, localPointer, Int(localLength), peerPointer, Int(peerLength)) == 1
                }
            }
        }
    }

    /// Path changes since the last call.
    public func pathEvents() -> [PathEvent] {
        lock.withLock {
            var events: [PathEvent] = []
            while let event = quiche_conn_path_event_next(connection) {
                defer { quiche_path_event_free(event) }
                var local = sockaddr_storage(), peer = sockaddr_storage()
                var localLength = socklen_t(0), peerLength = socklen_t(0)
                let make = { (QuicAddress(storage: local, length: localLength), QuicAddress(storage: peer, length: peerLength)) }
                switch quiche_path_event_type(event) {
                case QUICHE_PATH_EVENT_VALIDATED:
                    quiche_path_event_validated(event, &local, &localLength, &peer, &peerLength)
                    let (l, p) = make(); events.append(.validated(local: l, peer: p))
                case QUICHE_PATH_EVENT_FAILED_VALIDATION:
                    quiche_path_event_failed_validation(event, &local, &localLength, &peer, &peerLength)
                    let (l, p) = make(); events.append(.failedValidation(local: l, peer: p))
                case QUICHE_PATH_EVENT_PEER_MIGRATED:
                    quiche_path_event_peer_migrated(event, &local, &localLength, &peer, &peerLength)
                    let (l, p) = make(); events.append(.peerMigrated(local: l, peer: p))
                    // The end that is followed asks for an acknowledgement too, so its losses in the switch show as quickly as the mover's.
                    _ = quiche_conn_send_ack_eliciting(connection)
                case QUICHE_PATH_EVENT_CLOSED:
                    quiche_path_event_closed(event, &local, &localLength, &peer, &peerLength)
                    let (l, p) = make(); events.append(.closed(local: l, peer: p))
                default:
                    break
                }
            }
            return events
        }
    }

    /// What quiche has measured about the active path.
    public struct PathSample: Sendable, Equatable {
        public var roundTrip: Duration
        public var minimumRoundTrip: Duration
        public var congestionWindowBytes: Int
        /// Bytes a second the peer has acknowledged recently; low when little was sent.
        public var deliveryRateBytesPerSecond: UInt64
        /// The congestion controller's estimate of the path's capacity, bytes a second.
        public var bandwidthBytesPerSecond: UInt64
        public var lostBytes: UInt64
        public var sentBytes: UInt64
        /// The address at the other end of the path.
        public var peer: QuicAddress
    }

    public var pathSample: PathSample? {
        lock.withLock {
            // The path sending now, found by its flag: index 0 is the first path, which after a move is the one left behind, and its stale figures set the bitrate for the new one.
            var stats = quiche_path_stats()
            var index = 0
            var found = false
            while quiche_conn_path_stats(connection, index, &stats) == 0 {
                if stats.active { found = true; break }
                index += 1
            }
            guard found || quiche_conn_path_stats(connection, 0, &stats) == 0 else { return nil }
            return PathSample(
                roundTrip: .nanoseconds(Int64(stats.rtt)),
                minimumRoundTrip: .nanoseconds(Int64(stats.min_rtt)),
                congestionWindowBytes: stats.cwnd,
                deliveryRateBytesPerSecond: stats.delivery_rate,
                bandwidthBytesPerSecond: stats.max_bandwidth,
                lostBytes: stats.lost_bytes,
                sentBytes: stats.sent_bytes,
                peer: QuicAddress(storage: stats.peer_addr, length: stats.peer_addr_len)
            )
        }
    }

    /// Bytes of datagrams queued in quiche and not yet sent.
    public var datagramBacklogBytes: Int {
        max(0, lock.withLock { quiche_conn_dgram_send_queue_byte_size(connection) })
    }

    /// The largest datagram payload the current path takes, or nil before the peer has said it accepts datagrams.
    public var maxDatagramPayload: Int? {
        let length = lock.withLock { quiche_conn_dgram_max_writable_len(connection) }
        return length > 0 ? length : nil
    }
}
