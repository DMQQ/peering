package pl.dmq.peering.session.controller

import pl.dmq.peering.session.connection.CarryOverPolicy
import pl.dmq.peering.session.connection.ControlSilence
import pl.dmq.peering.session.connection.LivenessMonitor
import pl.dmq.peering.session.ports.Clock

/**
 * Judges the quiet of one link's control channel. [noteMove] and [notePicture] are called from other threads than
 * [check], which the link's tick owns, so what they share is volatile.
 */
internal class SilenceWatch(
    private val clock: Clock,
    private val liveness: LivenessMonitor,
    private val readyAtSeconds: Double,
) {
    enum class Outcome { Healthy, Quiet, MoveUnanswered }

    private val foreground = ControlSilence(SilencePolicy.limitSeconds(backgrounded = false))
    private val background = ControlSilence(SilencePolicy.limitSeconds(backgrounded = true))

    @Volatile
    private var previousCheckAtSeconds: Double? = null

    /** The answer window of a move that has not started its clock yet: the clock starts at the next check, once the new socket is up. */
    @Volatile
    private var pendingMoveWindowSeconds: Double? = null

    /** The window of a move whose clock waits for the transport to say the new path validated. */
    @Volatile
    private var awaitingValidationWindowSeconds: Double? = null

    @Volatile
    private var movedAtSeconds: Double? = null

    @Volatile
    private var moveWindowSeconds = CarryOverPolicy.ANSWER_AFTER_MOVE_SECONDS

    @Volatile
    private var lastPictureAtSeconds: Double? = null

    fun notePicture() {
        lastPictureAtSeconds = clock.monotonicSeconds()
    }

    /** The connection moved onto the phone's new network. The window depends on whether it went onto the relay or a direct path. */
    fun noteMove(ontoRelay: Boolean, awaitsValidation: Boolean) {
        val window = CarryOverPolicy.answerWindowSeconds(ontoDirectPath = !ontoRelay)
        if (awaitsValidation) awaitingValidationWindowSeconds = window else pendingMoveWindowSeconds = window
    }

    /** The moved path validated: the answer clock starts now, since a path that has not validated cannot be asked anything. */
    fun pathValidated() {
        val window = awaitingValidationWindowSeconds ?: return
        awaitingValidationWindowSeconds = null
        moveWindowSeconds = window
        movedAtSeconds = clock.monotonicSeconds()
    }

    /** Whether the control channel has been quiet long enough that taps may be going nowhere, though a moving picture can hide a short gap. */
    fun isStalled(): Boolean {
        val now = clock.monotonicSeconds()
        val reply = liveness.lastPongAtSeconds
        val restarted = liveness.restartedAtSeconds
        if (!foreground.isStalled(true, readyAtSeconds, reply, restarted, now)) return false
        val quietFor = now - listOfNotNull(reply ?: readyAtSeconds, restarted).max()
        val routeAnswering = routeAnsweredAt()?.let { now - it < ControlSilence.STALL_AFTER_SECONDS } == true
        return ControlSilence.showsStall(routeAnswering = routeAnswering, quietFor = quietFor)
    }

    fun check(backgrounded: Boolean): Outcome {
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
        )
        previousCheckAtSeconds = now
        val moveUnanswered = CarryOverPolicy.moveWentUnanswered(
            movedAt = movedAtSeconds,
            restartedAt = liveness.restartedAtSeconds,
            lastReplyAt = liveness.lastPongAtSeconds,
            now = now,
            windowSeconds = moveWindowSeconds,
        )
        return when {
            moveUnanswered -> Outcome.MoveUnanswered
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
        val window = pendingMoveWindowSeconds ?: return
        pendingMoveWindowSeconds = null
        moveWindowSeconds = window
        movedAtSeconds = now
    }
}
