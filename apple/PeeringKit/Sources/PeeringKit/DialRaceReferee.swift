import Foundation

/// Decides a dial race from what each leg reports, see ``DialRacePolicy`` for who beats whom. Time is passed in, so the grace can be tested without waiting.
public struct DialRaceReferee: Sendable {
    public enum Verdict: Equatable, Sendable {
        case keepWaiting
        /// The relay is ready and a free path is still dialling: ask again once ``DialRacePolicy/lanGrace`` has passed.
        case waitOutLANGrace
        /// A path failed with another still queued behind the head start: dial it now instead.
        case startQueuedDial
        case win(leg: Int)
    }

    private struct Leg: Sendable {
        let path: ConnectionPath
        var readyAt: TimeInterval?
        var failed = false
        var refusedOnQuota = false
    }

    private var legs: [Leg] = []
    public private(set) var winner: Int?
    private var graceRunning = false

    public init() {}

    @discardableResult
    public mutating func addLeg(_ path: ConnectionPath) -> Int {
        legs.append(Leg(path: path))
        return legs.count - 1
    }

    public mutating func legRefusedOnQuota(_ leg: Int) {
        legs[leg].refusedOnQuota = true
    }

    public mutating func legReady(_ leg: Int, at now: TimeInterval) -> Verdict {
        guard winner == nil else { return .keepWaiting }
        legs[leg].readyAt = now
        return settle(at: now)
    }

    /// A leg showing the pairing code wins at once: pairing ends only when the person confirms, so waiting for ready buffered the code unseen while the Mac held its one prompt for it, and the other leg was then refused as another pairing.
    public mutating func legIsPairing(_ leg: Int) -> Verdict {
        guard winner == nil else { return .keepWaiting }
        return decide(leg)
    }

    public mutating func legFailed(_ leg: Int, at now: TimeInterval, dialQueued: Bool) -> Verdict {
        guard winner == nil else { return .keepWaiting }
        legs[leg].failed = true
        let verdict = settle(at: now)
        if case .win = verdict { return verdict }
        if dialQueued { return .startQueuedDial }
        guard legs.allSatisfy(\.failed) else { return verdict }
        // A relay that refused on quota says why; the LAN's timeout, which often comes last, only says the Mac is not on this network.
        return decide(legs.firstIndex(where: \.refusedOnQuota) ?? leg)
    }

    public mutating func graceElapsed(at now: TimeInterval) -> Verdict {
        graceRunning = false
        guard winner == nil else { return .keepWaiting }
        return settle(at: now)
    }

    /// Losing legs whose relay ran out: only the allowance bar should hear of it, since the quota sheet would end the session that did win.
    public var losersOutOfAllowance: [Int] {
        guard let winner else { return [] }
        return legs.indices.filter { $0 != winner && legs[$0].refusedOnQuota }
    }

    /// Video goes over the control channel when the datagram lane fails; on the LAN that lane does not fail for reasons a fallback fixes.
    public var winnerFallsBackToControlVideo: Bool {
        guard let winner else { return false }
        return legs[winner].path != .lan
    }

    private mutating func settle(at now: TimeInterval) -> Verdict {
        let ready = Set(legs.filter { $0.readyAt != nil }.map(\.path))
        let failed = Set(legs.filter(\.failed).map(\.path))
        let relayReadyFor = legs.first { $0.path == .relay }?.readyAt.map { now - $0 }
        if let path = DialRacePolicy.winner(ready: ready, failed: failed, relayReadyFor: relayReadyFor),
           let index = legs.firstIndex(where: { $0.path == path && $0.readyAt != nil }) {
            return decide(index)
        }
        guard relayReadyFor != nil, !graceRunning else { return .keepWaiting }
        graceRunning = true
        return .waitOutLANGrace
    }

    private mutating func decide(_ leg: Int) -> Verdict {
        winner = leg
        return .win(leg: leg)
    }
}

/// Holds a racing leg's events until it wins, then hands them over in order. A lost stream description leaves the decoder unable to read until the next one, so nothing is dropped.
public final class HeldUntilAdmitted<Event: Sendable>: @unchecked Sendable {
    /// Guards `admitted` and `held`.
    private let lock = NSLock()
    private var admitted: Bool
    private var held: [Event] = []

    public init(admitted: Bool) {
        self.admitted = admitted
    }

    /// True when the event should go straight through; false when it was kept.
    public func pass(_ event: Event) -> Bool {
        lock.withLock {
            if admitted { return true }
            held.append(event)
            return false
        }
    }

    public var isAdmitted: Bool { lock.withLock { admitted } }

    /// Delivers under the lock, so an event arriving meanwhile waits and cannot overtake the held ones. `deliver` must not call back into this queue.
    public func admit(delivering deliver: (Event) -> Void) {
        lock.withLock {
            for event in held { deliver(event) }
            held = []
            admitted = true
        }
    }
}
