import Foundation

/// Tracks requests, not connections: a phone keeps every Mac connection and only the frame destination changes. Built from connections alone it would rebuild capture on every tab switch.
public struct VideoAudience<Peer: AnyObject> {
    public enum Seat: Equatable, Sendable {
        case unrelated
        case paused
        case waiting
        case attached
    }

    /// Capture start and stop are asynchronous while their ordering is visible to the user, so work
    /// carries the value it was scheduled under and is discarded when it no longer matches: a start
    /// queued for a client that has since asked for no frames must not run.
    public private(set) var generation: UInt64 = 0

    private var waiting: Peer?
    private var attached: Peer?
    /// Kept because a connection is the expensive thing to rebuild: a direct session's video socket
    /// costs a fresh TLS handshake, and a relayed session's is its control connection.
    private var paused: [Peer] = []
    /// Connections a newer one took the seat from, newest last. A phone dialling LAN and relay at once can have both legs reach this Mac, and the leg it keeps may be the one that arrived first: when the newer leg closes, the older one gets the picture back instead of being left without it.
    private var standby: [Peer] = []

    /// Enough for a dial race and a reconnect or two; older ones are forgotten.
    public static var standbyLimit: Int { 4 }

    public init() {}

    public var served: Peer? { attached ?? waiting }

    /// The question capture is started and stopped by, and deliberately not "is anything
    /// connected": a paused client holds a connection for minutes and wants no picture on it.
    public var isIdle: Bool { attached == nil && waiting == nil }

    public var pausedConnections: [Peer] { paused }

    public var standbyConnections: [Peer] { standby }

    /// The newest paused connection that matches. A phone killed while paused leaves its old connection here until the Mac notices, and the relaunched phone pauses a second one under the same key: resuming the first would serve a socket nobody is reading.
    public func newestPaused(where matches: (Peer) -> Bool) -> Peer? {
        paused.last(where: matches)
    }

    /// Forgets the paused connections that match and returns them, so the caller can close them. Run after a pause: the one just paused is the client's live connection, and any other it left here belongs to a session that is already gone.
    public mutating func dropPaused(where matches: (Peer) -> Bool) -> [Peer] {
        let dropped = paused.filter(matches)
        paused.removeAll(where: matches)
        return dropped
    }

    // MARK: - Transitions

    public mutating func connected(_ peer: Peer, described: Bool) {
        generation &+= 1
        paused.removeAll { $0 === peer }
        standby.removeAll { $0 === peer }

        if described {
            retire(waiting, for: peer)
            retire(attached, for: peer)
            waiting = nil
            attached = peer
        } else {
            retire(waiting, for: peer)
            waiting = peer
        }
    }

    public mutating func described() -> Peer? {
        guard let pending = waiting else { return nil }
        retire(attached, for: pending)
        waiting = nil
        attached = pending
        return pending
    }

    /// The newest connection that lost its seat and is still open, taken off standby for the caller to serve. Ask after the served connection closed.
    public mutating func nextStandby() -> Peer? {
        guard isIdle else { return nil }
        return standby.popLast()
    }

    /// Forgets the standby connections that match and returns them, so the caller can close them. For a client that paused: the phone keeps one connection, and the one it paused is it.
    public mutating func dropStandby(where matches: (Peer) -> Bool) -> [Peer] {
        let dropped = standby.filter(matches)
        standby.removeAll(where: matches)
        return dropped
    }

    private mutating func retire(_ displaced: Peer?, for successor: Peer) {
        guard let displaced, displaced !== successor else { return }
        standby.removeAll { $0 === displaced }
        standby.append(displaced)
        if standby.count > Self.standbyLimit { standby.removeFirst(standby.count - Self.standbyLimit) }
    }

    /// - Returns: where it was. ``Seat/unrelated`` covers both a socket that was never part of the
    ///   audience and one on standby, and a paused connection that closes reports its own case;
    ///   none of the three changes what the capture is doing.
    @discardableResult
    public mutating func closed(_ peer: Peer) -> Seat {
        let wasPaused = paused.contains { $0 === peer }
        paused.removeAll { $0 === peer }
        standby.removeAll { $0 === peer }

        let wasWaiting = waiting === peer
        let wasAttached = attached === peer
        guard wasWaiting || wasAttached else { return wasPaused ? .paused : .unrelated }

        if wasWaiting { waiting = nil }
        if wasAttached { attached = nil }
        generation &+= 1
        return wasAttached ? .attached : .waiting
    }

    /// - Returns: where the connection was. ``Seat/unrelated`` means this Mac was not serving it,
    ///   which is what keeps a pause per-peer: a client that never had the picture because a second
    ///   one took it has nothing to stop.
    @discardableResult
    public mutating func pause(_ peer: Peer) -> Seat {
        // A connection that asked for no frames must not be handed the picture later.
        standby.removeAll { $0 === peer }
        let wasWaiting = waiting === peer
        let wasAttached = attached === peer
        guard wasWaiting || wasAttached else { return .unrelated }

        if wasWaiting { waiting = nil }
        if wasAttached { attached = nil }
        generation &+= 1
        if !paused.contains(where: { $0 === peer }) { paused.append(peer) }
        return wasAttached ? .attached : .waiting
    }

    /// A source a client chose and a transport it asked for go with it: a replacement that has
    /// asked for nothing must not inherit them.
    public mutating func removeAll() {
        waiting = nil
        attached = nil
        paused.removeAll()
        standby.removeAll()
        generation &+= 1
    }
}
