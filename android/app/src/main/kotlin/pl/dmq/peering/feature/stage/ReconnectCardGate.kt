package pl.dmq.peering.feature.stage

import pl.dmq.peering.session.recovery.LinkRecoveryIndicator.Stage

/**
 * When the reconnect card shows, without letting it flicker: a blip too short to matter never shows it, and once it
 * has shown it finishes its steps and fades out as one piece, a stall that returns meanwhile carrying on the same card.
 * Times are the caller's clock in milliseconds.
 */
internal class ReconnectCardGate {
    private enum class Step { HIDDEN, PENDING, SHOWN, FINISHING, FADING }

    private var step = Step.HIDDEN
    private var since = 0L
    private var last: Stage? = null

    /** The stage the card is worded for: the live one, or the last one while it finishes. */
    val stage: Stage? get() = last.takeIf { step >= Step.SHOWN }

    /** Whether the card is on screen at all, including while it fades out. */
    val present: Boolean get() = step >= Step.SHOWN

    /** Whether the card should be at full strength; false while it fades out. */
    val visible: Boolean get() = step == Step.SHOWN || step == Step.FINISHING

    /** True once the stage has ended and the card is only finishing its steps. */
    val recovered: Boolean get() = step == Step.FINISHING || step == Step.FADING

    fun update(live: Stage?, linkRecovered: Boolean, nowMs: Long) {
        if (live != null) {
            last = live
            when (step) {
                Step.HIDDEN -> move(Step.PENDING, nowMs)
                Step.FINISHING, Step.FADING -> move(Step.SHOWN, nowMs)
                Step.PENDING, Step.SHOWN -> Unit
            }
            return
        }
        when (step) {
            Step.PENDING -> move(Step.HIDDEN, nowMs)
            Step.SHOWN -> move(if (linkRecovered) Step.FINISHING else Step.HIDDEN, nowMs)
            Step.HIDDEN, Step.FINISHING, Step.FADING -> Unit
        }
    }

    /** Moves the card on as time passes. */
    fun advance(nowMs: Long) {
        when {
            step == Step.PENDING && nowMs - since >= SHOW_AFTER_MS -> move(Step.SHOWN, nowMs)
            step == Step.FINISHING && nowMs - since >= FINISH_HOLD_MS -> move(Step.FADING, nowMs)
            step == Step.FADING && nowMs - since >= FADE_OUT_MS -> move(Step.HIDDEN, nowMs)
        }
    }

    /** When [advance] next has something to do, or null while nothing is pending. */
    fun nextWakeMs(): Long? = when (step) {
        Step.PENDING -> since + SHOW_AFTER_MS
        Step.FINISHING -> since + FINISH_HOLD_MS
        Step.FADING -> since + FADE_OUT_MS
        Step.HIDDEN, Step.SHOWN -> null
    }

    private fun move(next: Step, nowMs: Long) {
        step = next
        since = nowMs
    }

    companion object {
        /** A stage that clears sooner than this is never shown: it is a hiccup the link absorbed, not a reconnect. */
        const val SHOW_AFTER_MS = 450L
        const val FINISH_HOLD_MS = 1_100L
        const val FADE_IN_MS = 600
        const val FADE_OUT_MS = 450L
    }
}
