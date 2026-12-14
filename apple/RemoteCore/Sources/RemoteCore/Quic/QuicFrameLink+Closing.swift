import Foundation

extension QuicFrameLink {
    /// Lets what was sent before it leave first, up to ``closeDrainLimit``, then sends the close at once and reports it here.
    /// A fixed 0.2 s cancel lost the last frames (the phone's "forget me" among them) on a slow link: once a close is queued quiche emits only the close.
    public func close(reason: String = "closed") {
        let current = lock.withLock { () -> QuicSession? in self.session }
        carrier.queue.async { [self] in
            guard let current else { return closed() }
            drainThenClose(current, reason: reason, deadline: .now + Self.closeDrainLimit, graceUntil: nil)
        }
    }

    static let closeDrainLimit: Duration = .seconds(3)

    /// On the carrier's queue. Drained means quiche took every frame and the pacer wrote every packet; one round trip more lets a lost last packet be repaired.
    func drainThenClose(_ session: QuicSession, reason: String, deadline: ContinuousClock.Instant, graceUntil: ContinuousClock.Instant?) {
        carrier.flush()
        let now = ContinuousClock.now
        var grace = graceUntil
        if grace == nil, session.unsentBytes == 0, !carrier.hasPacedPackets() {
            let roundTrip = session.connection.pathSample?.roundTrip ?? .milliseconds(100)
            grace = now + min(roundTrip, .milliseconds(500))
        }
        if now < deadline, grace.map({ now < $0 }) ?? true, !session.connection.isClosed {
            carrier.queue.asyncAfter(deadline: .now() + .milliseconds(20)) { [self] in
                drainThenClose(session, reason: reason, deadline: deadline, graceUntil: grace)
            }
            return
        }
        session.connection.close(reason: reason)
        carrier.flush()
        carrier.writePacedNow()
        closed()
    }
}
