import Foundation

extension QuicListener {
    final class Entry {
        let connection: QuicConnection
        let link: QuicFrameLink
        var timer: DispatchSourceTimer?
        var ids: Set<Data> = []
        /// The destination id of the Initial that opened this connection, which the client keeps using until it hears a reply.
        var initialID: Data?
        let opened = ContinuousClock.now
        let source: String
        var pacer: QuicPacer?
        /// The relay port each peer address was last heard through; an address absent here is answered from the listener's own socket.
        var replyVia: [QuicAddress: Int32] = [:]
        /// The local address each peer address last sent to on the listener's own socket, so the reply comes from it.
        var replyFrom: [QuicAddress: in6_addr] = [:]
        var lastHeard: ContinuousClock.Instant?

        init(connection: QuicConnection, link: QuicFrameLink, source: String) {
            self.connection = connection
            self.link = link
            self.source = source
        }

        var isHalfOpen: Bool { !connection.isEstablished }
    }

    final class RelayPort {
        let fd: Int32
        let route: QuicEndpoint.RelayRoute
        let opened = ContinuousClock.now
        var source: DispatchSourceRead?
        var owner: ObjectIdentifier?
        var lastHeard: ContinuousClock.Instant?
        var lastBound = ContinuousClock.now
        /// The relay answered over UDP, so it knows where this port is.
        var answered = false
        var carrier: RelayStreamCarrier?

        init(fd: Int32, route: QuicEndpoint.RelayRoute) {
            self.fd = fd
            self.route = route
        }
    }
}

/// Lets a link's carrier closures reach the entry that owns the link without the link owning the entry.
/// `@unchecked Sendable`: `entry` is written once, in `accept`, and read only by the carrier's closures, all of them on the listener's queue.
final class EntryBox: @unchecked Sendable {
    weak var entry: AnyObject?
}
