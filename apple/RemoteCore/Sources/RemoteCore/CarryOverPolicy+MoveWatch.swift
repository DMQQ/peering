import Foundation

extension CarryOverPolicy {
    /// The wait for the Mac's first reply after the connection changed path. It follows the connection: a second move before the reply restarts the wait on the new path and by the new path's figure.
    /// Trap: judged by the relay's 1.2 s after the connection had already moved on to a direct path, this ended a working session (2026-12-27).
    struct MoveWatch: Equatable, Sendable {
        /// When the run of moves still unanswered began: a reply since then answers all of them.
        private(set) var beganAt: TimeInterval?
        private(set) var movedAt: TimeInterval?
        private(set) var isOnRelay = false

        func isAwaitingReply(lastReplyAt: TimeInterval?) -> Bool {
            beganAt.map { (lastReplyAt ?? 0) < $0 } ?? false
        }

        /// The connection moved. `arms` says the Mac has this move to answer; one it need not answer still restarts a wait already running.
        /// `began` is when the move was started, for a carry-over, whose relay path takes a while to validate.
        mutating func moved(ontoRelay: Bool, arms: Bool, began: TimeInterval? = nil, lastReplyAt: TimeInterval?, now: TimeInterval) {
            let isAwaiting = isAwaitingReply(lastReplyAt: lastReplyAt)
            guard arms || isAwaiting else { return }
            if !isAwaiting { beganAt = began ?? now }
            movedAt = now
            isOnRelay = ontoRelay
        }

        func wentUnanswered(restartedAt: TimeInterval?, lastReplyAt: TimeInterval?, evidence: PathEvidence, now: TimeInterval) -> Bool {
            CarryOverPolicy.moveWentUnanswered(
                movedAt: movedAt, restartedAt: restartedAt, lastReplyAt: lastReplyAt, now: now,
                after: isOnRelay ? answerAfterMove : answerAfterDirectMove, beganAt: beganAt, evidence: evidence
            )
        }
    }
}
