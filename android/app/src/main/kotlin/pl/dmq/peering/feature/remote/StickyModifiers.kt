package pl.dmq.peering.feature.remote

import pl.dmq.peering.session.screen.shortcuts.ModifierHoldRule
import pl.dmq.peering.wire.KeyDown
import pl.dmq.peering.wire.KeyUp
import pl.dmq.peering.wire.Modifiers
import pl.dmq.peering.wire.RemoteCommand

/**
 * Tap-to-latch modifiers. A tap holds the modifier on the Mac until the next key; a second tap inside [DOUBLE_TAP_MS]
 * locks it until tapped again. Each change is a real key press on the Mac, because a flag on the next keystroke is not
 * the same thing to every app. Not thread safe.
 */
class StickyModifiers {
    private val latches = StickyModifier.entries.associateWith { ModifierLatch.OFF }.toMutableMap()
    private val lastTapMs = mutableMapOf<StickyModifier, Long>()
    private val holds = mutableMapOf<StickyModifier, Hold>()
    private var keyCount = 0

    private class Hold(val wasLatched: Boolean, val keyCountAtPress: Int)

    fun latches(): Map<StickyModifier, ModifierLatch> = latches.toMap()

    fun activeModifiers(): Modifiers = Modifiers(
        StickyModifier.entries
            .filter { latches.getValue(it) != ModifierLatch.OFF }
            .fold(0L) { bits, modifier -> bits or modifier.bit },
    )

    fun hasActive(): Boolean = latches.values.any { it != ModifierLatch.OFF }

    fun tap(modifier: StickyModifier, timeMs: Long): List<RemoteCommand> {
        val before = latches.getValue(modifier)
        val after = when (before) {
            ModifierLatch.OFF -> ModifierLatch.LATCHED
            ModifierLatch.LATCHED -> if (isDoubleTap(modifier, timeMs)) ModifierLatch.LOCKED else ModifierLatch.OFF
            ModifierLatch.LOCKED -> ModifierLatch.OFF
        }
        latches[modifier] = after
        lastTapMs[modifier] = timeMs
        return when {
            before == ModifierLatch.OFF -> listOf(KeyDown(modifier.keyCode, activeModifiers()))
            after == ModifierLatch.OFF -> listOf(KeyUp(modifier.keyCode, activeModifiers()))
            else -> emptyList()
        }
    }

    /** A finger came down on [modifier]: it is held at once, and through every key pressed before the finger lifts. */
    fun press(modifier: StickyModifier): List<RemoteCommand> {
        val wasLatched = latches.getValue(modifier) != ModifierLatch.OFF
        holds[modifier] = Hold(wasLatched, keyCount)
        if (wasLatched) return emptyList()
        latches[modifier] = ModifierLatch.LATCHED
        return listOf(KeyDown(modifier.keyCode, activeModifiers()))
    }

    /** The finger lifted. With no key pressed meanwhile the touch counts as a tap. */
    fun lift(modifier: StickyModifier, timeMs: Long): List<RemoteCommand> {
        val hold = holds.remove(modifier) ?: return emptyList()
        val pressedKeys = keyCount > hold.keyCountAtPress
        val releases = ModifierHoldRule.releasesOnLift(hold.wasLatched, pressedKeys)
        if (releases && hold.wasLatched) return tap(modifier, timeMs)
        if (releases) return release(listOf(modifier))
        if (!pressedKeys) lastTapMs[modifier] = timeMs
        return emptyList()
    }

    /** Releases every latch that was for one key. Locked and held modifiers stay down. */
    fun afterKey(): List<RemoteCommand> {
        keyCount++
        return release(latches.filter { it.value == ModifierLatch.LATCHED && it.key !in holds }.keys)
    }

    /** Lets every modifier go, however it is down. */
    fun releaseAll(): List<RemoteCommand> {
        holds.clear()
        return release(latches.filterValues { it != ModifierLatch.OFF }.keys)
    }

    private fun release(modifiers: Collection<StickyModifier>): List<RemoteCommand> {
        val released = modifiers.toList()
        released.forEach { latches[it] = ModifierLatch.OFF }
        return released.map { KeyUp(it.keyCode, activeModifiers()) }
    }

    private fun isDoubleTap(modifier: StickyModifier, timeMs: Long): Boolean {
        val previous = lastTapMs[modifier] ?: return false
        return timeMs - previous <= DOUBLE_TAP_MS
    }

    companion object {
        const val DOUBLE_TAP_MS = 350L
    }
}
