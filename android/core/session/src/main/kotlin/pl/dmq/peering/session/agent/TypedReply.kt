package pl.dmq.peering.session.agent

import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow

private const val FADE = 0.35
private const val STAGGER = 0.024
private const val SPREAD = 0.12
private const val QUIET = 0.4
private const val BREATH = 1.2
private const val SHOWN = -1_000.0

/** When each word of a reply that is still arriving appeared, so new ones fade in as the iPhone's do. Times are seconds. */
class TypedReply {
    private val births = mutableListOf<Double>()
    private var cursorFrom = 0.0
    private var arrived = false

    /** Call when the text changes. What is there the first time is shown at once. */
    fun advance(tokens: Int, now: Double) {
        if (!arrived) {
            arrived = true
            cursorFrom = now
            repeat(tokens) { births += SHOWN }
            return
        }
        while (births.size > tokens) births.removeAt(births.lastIndex)
        val first = births.size
        while (births.size < tokens) {
            val birth = now + min((births.size - first) * STAGGER, SPREAD)
            births += max(birth, births.lastOrNull() ?: birth)
        }
    }

    fun opacity(token: Int, now: Double): Float {
        val birth = births.getOrNull(token) ?: return 1f
        val progress = ((now - birth) / FADE).coerceIn(0.0, 1.0)
        return (1 - (1 - progress).pow(3)).toFloat()
    }

    fun isSettled(now: Double): Boolean = births.lastOrNull()?.let { now >= it + FADE } ?: true

    /** Solid while words land, then breathing slowly between full and 55%. */
    fun cursorOpacity(now: Double): Float {
        val quiet = now - max((births.lastOrNull() ?: SHOWN) + FADE, cursorFrom) - QUIET
        return if (quiet <= 0) 1f else (0.775 + 0.225 * cos(quiet * 2 * PI / BREATH)).toFloat()
    }

    companion object {
        /** Where each word starts; a word keeps the space after it. */
        fun tokenStarts(text: String): List<Int> =
            text.indices.filter { it == 0 || (!text[it].isWhitespace() && text[it - 1].isWhitespace()) }
    }
}
