import Foundation

/// Whether the Mac still answers on the control channel: the pings in flight, when it last answered, and what the last look at the silence found.
/// A value with no lock and no clock of its own: ``ClientSession`` holds one under its lock, tells it what happened and when, and carries out what ``check(now:lastPictureAt:moveUnderway:)`` returns.
struct ControlLiveness: Sendable {
    typealias Instant = ContinuousClock.Instant

    /// What a look at the silence asks of the session, in the order it is to be done.
    enum Action: Equatable, Sendable {
        /// The screen's stall changed: say so.
        case reportStall(Bool)
        /// Neither a picture nor a path pong came lately, so the path may be gone: weigh leaving it. `quietFor` is since the last pong.
        case considerLeavingPath(quietFor: Duration?)
        /// The app was not running since the look `sinceLastCheck` ago: ask the Mac instead of judging by that silence.
        case sendPing(sinceLastCheck: Duration)
        /// The control channel has not answered for `quietFor`: end the session.
        case declareDead(quietFor: Duration, routeAnsweredAgo: Duration?)
    }

    /// What a pong said.
    struct Answer: Equatable, Sendable {
        /// Since the reply before it, when that was long enough to be worth a line in the log.
        let afterGap: Duration?
        /// The figure to report, nil when the pong answered no ping still in flight.
        let roundTripMilliseconds: Double?
    }

    /// The rule that turns a silent control channel into a failure. Nothing else reports it: a dead path leaves the picture frozen while every layer waits for an error.
    static let silence = ControlSilence()

    /// How long a round trip stays in the reported figure: a duration, not a count, so one bad round trip does not own it.
    static let latencyWindow: Duration = .seconds(10)

    /// Pings go every second, so a longer gap between replies is worth a line.
    static let replyGapWorthLogging: Duration = .milliseconds(1500)

    private var pingLedger = PingLedger()
    private var latency = LatencyWindow(length: ControlLiveness.latencyWindow)
    /// The silence's baseline until the first pong arrives. Without it, a session whose first pong is late would be judged against a silence that began before it existed.
    private(set) var readyAt: Instant?
    /// A pong is the only proof the control channel works.
    private(set) var lastReplyAt: Instant?
    /// The last answer to a ping on the datagram path: proof the route carries both ways, whatever the control channel is waiting on.
    private var lastPathReplyAt: Instant?
    private var lastCheckAt: Instant?
    /// When a look last found the app had been frozen, or the path moved: the silence is counted from here when it is later than the last pong.
    private(set) var silenceRestartedAt: Instant?
    private var reportedStall = false
    /// The app came back from the background and the Mac has not answered since: it may have dropped the session meanwhile, which no move to another path can cure.
    private(set) var awaitsAnswerAfterReturn = false

    var roundTripMilliseconds: Double? { latency.reported }

    mutating func becameReady(at now: Instant) {
        readyAt = now
    }

    mutating func appReturned() {
        awaitsAnswerAfterReturn = true
    }

    /// The ping to send, numbered so its pong can be measured against it.
    mutating func pingSent(at now: Instant) -> PingLedger.Ping {
        pingLedger.record(now: now)
    }

    /// `sequence` is nil for a pong that echoes nothing. A pong that answers no ping in flight still proves the channel works.
    mutating func pongArrived(sequence: UInt64?, at now: Instant) -> Answer {
        let gap = lastReplyAt.map { now - $0 }
        lastReplyAt = now
        awaitsAnswerAfterReturn = false
        let afterGap = gap.flatMap { $0 > Self.replyGapWorthLogging ? $0 : nil }
        guard let ping = pingLedger.answered(sequence: sequence) else { return Answer(afterGap: afterGap, roundTripMilliseconds: nil) }
        latency.add((now - ping.sentAt) / .milliseconds(1), at: now)
        return Answer(afterGap: afterGap, roundTripMilliseconds: latency.reported)
    }

    mutating func pathAnswered(at now: Instant) {
        lastPathReplyAt = now
    }

    /// A move is a new path to judge: the silence that caused it must not end the session before the move has had its turn.
    mutating func pathMoved(at now: Instant) {
        silenceRestartedAt = now
    }

    /// Whether the screen should say the link is stalled as a move starts, recorded as said. See ``CarryOverPolicy/raisesStallAsMoveStarts(isReportedMove:alreadyStalled:)``.
    mutating func raisesStallAsMoveStarts(isReportedMove: Bool) -> Bool {
        let raises = CarryOverPolicy.raisesStallAsMoveStarts(isReportedMove: isReportedMove, alreadyStalled: reportedStall)
        if raises { reportedStall = true }
        return raises
    }

    /// Whether a pong has come since a question asked at `askedAt`.
    func hasAnswered(since askedAt: Instant) -> Bool {
        lastReplyAt.map { $0 >= askedAt } ?? false
    }

    /// One look by the silence watchdog, recorded as taken. Only for a session that is ready.
    /// A picture or a path pong both prove the Mac is sending to this phone; the path pong also on a still screen, where no picture comes.
    mutating func check(now: Instant, lastPictureAt: Instant?, moveUnderway: Bool) -> [Action] {
        let previousCheckAt = lastCheckAt
        let routeAnsweredAt = [lastPictureAt, lastPathReplyAt].compactMap { $0 }.max()
        // `ControlSilence` counts in seconds and only compares them, so each stamp goes to it as seconds from this look, negative for the past.
        func seconds(_ stamp: Instant?) -> TimeInterval? { stamp.map { ($0 - now).seconds } }
        let verdict = Self.silence.judge(
            isReady: true, readyAt: seconds(readyAt), lastReplyAt: seconds(lastReplyAt), restartedAt: seconds(silenceRestartedAt),
            previousCheckAt: seconds(previousCheckAt), lastPictureAt: seconds(routeAnsweredAt), moveUnderway: moveUnderway, now: 0
        )
        lastCheckAt = now
        if verdict == .resumedFromFreeze { silenceRestartedAt = now }
        let quietFor = (lastReplyAt ?? readyAt).map { now - $0 }
        // Pong delays behind a keyframe burst are not a dead link while pictures keep arriving; showing Reconnecting or moving to the relay then was a false alarm.
        let routeAnswering = routeAnsweredAt.map { (now - $0).seconds < ControlSilence.stallAfter } ?? false
        let quietSeconds = quietFor?.seconds ?? 0
        // A move restarts the silence without an answer, so a stall already said stands until one comes.
        let stillUnanswered = reportedStall && quietSeconds > ControlSilence.stallAfter
        let stalled = ControlSilence.showsStall(routeAnswering: routeAnswering, quietFor: quietSeconds)
            && (stillUnanswered || Self.silence.isStalled(isReady: true, readyAt: seconds(readyAt), lastReplyAt: seconds(lastReplyAt), restartedAt: seconds(silenceRestartedAt), now: 0))

        var actions: [Action] = []
        if stalled != reportedStall { actions.append(.reportStall(stalled)) }
        reportedStall = stalled
        if !routeAnswering { actions.append(.considerLeavingPath(quietFor: quietFor)) }
        switch verdict {
        case .healthy:
            break
        case .resumedFromFreeze:
            actions.append(.sendPing(sinceLastCheck: previousCheckAt.map { now - $0 } ?? .zero))
        case .expired:
            // With no pong and no ready moment there is no silence to name, and nothing is ended on a restart alone.
            if let quietFor { actions.append(.declareDead(quietFor: quietFor, routeAnsweredAgo: lastPathReplyAt.map { now - $0 })) }
        }
        return actions
    }
}
