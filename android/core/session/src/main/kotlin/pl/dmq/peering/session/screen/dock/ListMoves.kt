package pl.dmq.peering.session.screen.dock

import kotlin.math.roundToInt

/** The list with the item at [from] moved to [to]; unchanged when either is outside it. */
fun <T> List<T>.moved(from: Int, to: Int): List<T> {
    if (from !in indices || to !in indices) return this
    return toMutableList().also { it.add(to, it.removeAt(from)) }
}

/** Where a row dragged [rows] row heights away from [from] would land in a list of [count]. */
fun dragTarget(from: Int, rows: Float, count: Int): Int = (from + rows.roundToInt()).coerceIn(0, (count - 1).coerceAtLeast(0))
