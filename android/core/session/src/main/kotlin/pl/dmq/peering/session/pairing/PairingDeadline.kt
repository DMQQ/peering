package pl.dmq.peering.session.pairing

import java.util.Locale

/** How long the computer still holds a pairing open, in the caller's clock of milliseconds (PairingCountdown.swift). */
object PairingDeadline {
    /** The computer's hold on a pairing that starts waiting. */
    private const val HOLD_MS = 180_000L

    /** Once the code is in, how long the computer waits for its own Approve click. */
    private const val APPROVAL_MS = 120_000L

    fun starting(nowMs: Long): Long = nowMs + HOLD_MS

    fun afterEntry(deadlineMs: Long, nowMs: Long): Long = minOf(deadlineMs, nowMs + APPROVAL_MS)

    /** "m:ss", rounded up so that 0:00 is never shown; null once the deadline has passed. */
    fun remaining(deadlineMs: Long, nowMs: Long): String? {
        val seconds = (deadlineMs - nowMs + 999) / 1_000
        if (deadlineMs <= nowMs) return null
        return String.format(Locale.ROOT, "%d:%02d", seconds / 60, seconds % 60)
    }
}
