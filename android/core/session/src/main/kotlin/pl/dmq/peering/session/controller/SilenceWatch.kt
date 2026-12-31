package pl.dmq.peering.session.controller

import java.util.concurrent.atomic.AtomicReference
import pl.dmq.peering.session.connection.CarryOverPolicy
import pl.dmq.peering.session.connection.ControlSilence
import pl.dmq.peering.session.connection.LivenessMonitor
import pl.dmq.peering.session.connection.MoveWatch
import pl.dmq.peering.session.connection.PathEvidence
import pl.dmq.peering.session.ports.Clock
import pl.dmq.peering.session.ports.PathReading

/**
 * Judges the quiet of one link's control channel. [noteMove] and [notePicture] are called from other threads than
 * [check], which the link's tick owns, so what they share is volatile.
 */
internal class SilenceWatch(
    private val clock: Clock,
    private val liveness: LivenessMonitor,
    private val readyAtSeconds: Double,
    private val pathReading: () -> PathReading? = { null },
) {
    enum class Outcome { Healthy, AskAgain, Quiet, MoveUnanswered }

    private val foreground = ControlSilence(SilencePolicy.limitSeconds(backgrounded = false))
    private val background = ControlSilence(SilencePolicy.limitSeconds(backgrounded = true))

    @Volatile
    private var previousCheckAtSeconds: Double? = null

    @Volatile
    private var returnedAtSeconds: Double? = null
    private val returnCheck = ReturnCheck(liveness)

    private class FollowedMove(val ontoRelay: Boolean, val sinceSeconds: Double)

    /** A move that has not started its clock yet: the clock starts at the next check, once the new socket is up. */
    @Volatile
    private var pendingMove: FollowedMove? = null

    /** A move whose clock waits for the transport to say the new path validated; the link thread and the tick both take it. */
    private val awaitingValidation = AtomicReference<FollowedMove?>(null)

    private val moves = AtomicReference(MoveWatch())

    @Volatile
    var lastPictureAtSeconds: Double? = null
        private set

    fun notePicture() {
        lastPictureAtSeconds = clock.monotonicSeconds()
    }

    /** The app came back from the background, where it could hear nothing: the silence counts from now, and the caller pings the host at once. */
    fun appReturned() {
        liveness.resetSilence()
        val now = clock.monotonicSeconds()
        returnedAtSeconds = now
        returnCheck.begin(now)
    }

    fun appLeft() = returnCheck.cancel()

    /** The session is being carried onto the relay: the screen says so at once, since the silence starts over with the move. */
    fun moveStarts() {
        cancelMove()
        liveness.resetSilence()
        isStalled = true
    }

    /** The connection moved onto the phone's new network. The window depends on whether it went onto the relay or a direct path. */
    fun noteMove(ontoRelay: Boolean, awaitsValidation: Boolean) {
        val move = FollowedMove(ontoRelay, clock.monotonicSeconds())
        if (awaitsValidation) awaitingValidation.set(move) else pendingMove = move
    }

    /**
     * The connection moved between the relay and a direct path. A move back to the relay is a new path to judge, and so is one
     * made before the last was answered: the silence that caused it must not end the session before the move has had its turn.
     * [began] is when a carry onto the relay was started.
     */
    fun moved(ontoRelay: Boolean, arms: Boolean, began: Double? = null) {
        val reply = liveness.lastPongAtSeconds
        val now = clock.monotonicSeconds()
        val before = moves.getAndUpdate { it.moved(ontoRelay, arms, reply, now, began) }
        if (ontoRelay || before.isAwaitingReply(reply)) liveness.resetSilence()
    }

    /** The move did not happen after all (the connection refused it), so no answer is owed. */
    fun cancelMove() {
        awaitingValidation.set(null)
        pendingMove = null
    }

    /** The moved path validated: the answer clock starts now, since a path that has not validated cannot be asked anything. */
    fun pathValidated() {
        startClock(awaitingValidation.getAndSet(null) ?: return, clock.monotonicSeconds())
    }

    private fun startClock(move: FollowedMove, now: Double) {
        val reply = liveness.lastPongAtSeconds
        moves.updateAndGet { it.moved(move.ontoRelay, arms = true, reply, now) }
    }

    /** The slower of the two round trips: a pong that needed a retransmission is how long this path takes to answer. */
    private fun evidence(now: Double): PathEvidence {
        val reading = pathReading()
        val answered = liveness.smoothedLatencyMillis()?.let { it / MILLIS_PER_SECOND }
        return PathEvidence(
            transportQuietFor = reading?.quietForSeconds,
            roundTrip = listOfNotNull(answered, reading?.roundTripSeconds).maxOrNull(),
            settledFor = now - readyAtSeconds,
        )
    }

    /** Whether the control channel was quiet at the last check for long enough that taps may be going nowhere, though a moving picture can hide a short gap. */
    @Volatile
    var isStalled = false
        private set

    private fun judgeStall(now: Double): Boolean {
        val reply = liveness.lastPongAtSeconds
        val quietFor = now - (reply ?: readyAtSeconds)
        if (!ControlSilence.showsStall(routeAnswering = isRouteAnswering(now), quietFor = quietFor)) return false
        // A move restarts the silence without an answer, so a stall already said stands until one comes.
        if (isStalled && quietFor > ControlSilence.STALL_AFTER_SECONDS) return true
        return foreground.isStalled(true, readyAtSeconds, reply, liveness.restartedAtSeconds, now)
    }

    private fun isRouteAnswering(now: Double) = routeAnsweredAt()?.let { now - it < ControlSilence.STALL_AFTER_SECONDS } == true

    /** Why the path in use should be left for the relay, or null while it is kept. */
    fun reasonToLeavePath(): CarryOverPolicy.CarryReason? {
        val now = clock.monotonicSeconds()
        val reply = liveness.lastPongAtSeconds
        // A computer that dropped the session while the app was away ignores its packets, which no move to another path can cure.
        if (returnedAtSeconds?.let { (reply ?: 0.0) < it } == true || isRouteAnswering(now)) return null
        val since = listOfNotNull(reply ?: readyAtSeconds, liveness.restartedAtSeconds).max()
        return CarryOverPolicy.carryReason(now - since, evidence(now))
    }

    /** [moveUnderway]: the connection is moving back to the relay, which is silent until it lands. */
    fun check(backgrounded: Boolean, moveUnderway: Boolean = false): Outcome {
        val now = clock.monotonicSeconds()
        // Time the app spent frozen is not the host's silence, for the move wait as much as for the limit.
        if (previousCheckAtSeconds?.let { now - it > ControlSilence.FREEZE_GAP_SECONDS } == true) liveness.resetSilence()
        startMoveClock(now)
        val verdict = (if (backgrounded) background else foreground).judge(
            isReady = true,
            readyAt = readyAtSeconds,
            lastReplyAt = liveness.lastPongAtSeconds,
            restartedAt = liveness.restartedAtSeconds,
            previousCheckAt = previousCheckAtSeconds,
            lastPictureAt = routeAnsweredAt(),
            now = now,
            moveUnderway = moveUnderway,
        )
        previousCheckAtSeconds = now
        isStalled = judgeStall(now)
        val moveUnanswered = moves.get().wentUnanswered(liveness.restartedAtSeconds, liveness.lastPongAtSeconds, evidence(now), now)
        val returned = returnCheck.judge(now)
        return when {
            moveUnanswered -> Outcome.MoveUnanswered
            returned == ReturnCheck.Verdict.UNANSWERED -> Outcome.Quiet
            returned == ReturnCheck.Verdict.ASK_AGAIN -> Outcome.AskAgain
            verdict == ControlSilence.Verdict.Expired -> Outcome.Quiet
            else -> {
                if (verdict == ControlSilence.Verdict.ResumedFromFreeze) liveness.resetSilence()
                Outcome.Healthy
            }
        }
    }

    /** A picture or a path pong: either proves the host is sending to this phone, and the pong does on a still screen where no picture comes. */
    private fun routeAnsweredAt(): Double? = listOfNotNull(lastPictureAtSeconds, liveness.lastPathPongAtSeconds).maxOrNull()

    private fun startMoveClock(now: Double) {
        // A path that never validates (quiche's failed validation is not reported) must not leave the move unjudged.
        awaitingValidation.get()?.let { waiting ->
            if (now - waiting.sinceSeconds >= VALIDATION_GRACE_SECONDS && awaitingValidation.compareAndSet(waiting, null)) startClock(waiting, now)
        }
        val move = pendingMove ?: return
        pendingMove = null
        startClock(move, now)
    }

    private companion object {
        /** How long a move may wait to see its path validated before it is judged as if it had. */
        const val VALIDATION_GRACE_SECONDS = 3.0
        const val MILLIS_PER_SECOND = 1000
    }
}
