package pl.dmq.peering.feature.remote

import androidx.compose.foundation.background
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Bolt
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.feature.remote.dictation.DictationNotice
import pl.dmq.peering.feature.remote.dictation.DictationOverlay
import pl.dmq.peering.feature.remote.dictation.VoiceDictation
import pl.dmq.peering.session.screen.shortcuts.ShortcutSuggestions
import pl.dmq.peering.session.screen.shortcuts.SuggestionContext
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.SessionIcons
import pl.dmq.peering.ui.kit.blockTouches
import pl.dmq.peering.ui.kit.sessionSurface
import pl.dmq.peering.ui.kit.tappable
import pl.dmq.peering.ui.theme.CompactKeyShape
import pl.dmq.peering.ui.theme.KeyboardBarShape
import pl.dmq.peering.ui.theme.PeeringColors

/** What the keys under the keyboard send. Each key goes through the presenter so a latched modifier applies and is released. */
class KeyboardKeys(
    val latches: Map<StickyModifier, ModifierLatch>,
    val onHide: () -> Unit,
    val onModifier: (StickyModifier) -> Unit,
    val onKey: (Int, Long) -> Unit,
    val onEnter: () -> Unit,
    val dictation: VoiceDictation,
    val onDictated: (String) -> Unit,
    val mode: MutableState<KeyStripMode> = mutableStateOf(KeyStripMode.KEYS),
    val suggestions: SuggestionContext? = null,
)

/**
 * The card above the system keyboard: Done, dictate, the mode switch and the keys of that mode scroll together, and
 * Return stays put at the end. The dock is behind the keyboard, so these are the keys a phone keyboard lacks.
 */
@Composable
fun KeyboardBar(keys: KeyboardKeys, modifier: Modifier = Modifier, landscape: Boolean = false) {
    DisposableEffect(keys.dictation) { onDispose(keys.dictation::cancel) }
    Box(
        modifier = modifier.fillMaxWidth().sessionSurface(KeyboardBarShape).blockTouches().padding(vertical = if (landscape) 8.dp else 10.dp),
        contentAlignment = Alignment.CenterStart,
    ) {
        if (keys.dictation.state == VoiceDictation.State.Idle) {
            StripRow(keys)
        } else {
            Box(Modifier.padding(horizontal = 4.dp)) { Dictating(keys.dictation) }
        }
    }
}

@Composable
private fun Dictating(dictation: VoiceDictation) {
    when (dictation.state) {
        VoiceDictation.State.Listening, VoiceDictation.State.Finishing -> DictationOverlay(dictation)
        VoiceDictation.State.Denied -> DictationNotice(denied = true, dismiss = dictation::dismissMessage)
        VoiceDictation.State.Unavailable -> DictationNotice(denied = false, dismiss = dictation::dismissMessage)
        VoiceDictation.State.Idle -> Unit
    }
}

@Composable
private fun StripRow(keys: KeyboardKeys) {
    var mode by keys.mode
    Row(verticalAlignment = Alignment.CenterVertically) {
        Row(
            Modifier.weight(1f).horizontalScroll(rememberScrollState()).padding(horizontal = 10.dp),
            horizontalArrangement = Arrangement.spacedBy(6.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            DoneKey(keys.onHide)
            StripKey(stringResource(R.string.dictation_start), { keys.dictation.start(keys.onDictated) }, icon = SessionIcons.microphone)
            StripKey(stringResource(mode.next.nameRes()), { mode = mode.next }, icon = mode.next.icon(), face = mode.next.face())
            Box(Modifier.width(1.dp).height(24.dp).background(PeeringColors.ink.copy(alpha = 0.2f)))
            when (mode) {
                KeyStripMode.KEYS -> KeysMode(keys)
                KeyStripMode.SHORTCUTS -> ShortcutsMode(keys)
                KeyStripMode.FUNCTION_KEYS -> FunctionKey.entries.forEach { StripKey(it.name, { keys.onKey(it.macKeyCode, 0L) }, face = it.name) }
            }
        }
        Box(Modifier.padding(end = 10.dp)) {
            StripKey(stringResource(R.string.key_strip_return), keys.onEnter, icon = SessionIcons.enter)
        }
    }
}

@Composable
private fun ShortcutsMode(keys: KeyboardKeys) {
    val suggested = suggestedKeys(keys.suggestions).map { StripShortcut(it.id, it.title, it.keyCode, it.modifiers) }
    val general = KeyStrip.shortcuts.map { StripShortcut(it.id, stringResource(it.titleRes), it.keyCode, it.modifiers) }
    val ordered = ShortcutSuggestions.ordered(suggested, general) { it.keyCode to it.modifiers }
    ordered.forEachIndexed { index, shortcut ->
        StripKey(shortcut.title, { keys.onKey(shortcut.keyCode, shortcut.modifiers) }, face = shortcut.title, suggested = index < suggested.size)
    }
}

private class StripShortcut(val id: String, val title: String, val keyCode: Int, val modifiers: Long)

@Composable
private fun KeysMode(keys: KeyboardKeys) {
    StripKey(stringResource(R.string.remote_key_escape), { keys.onKey(ESCAPE, 0L) }, face = "esc")
    StripKey(stringResource(R.string.remote_key_tab), { keys.onKey(TAB, 0L) }, icon = SessionIcons.tab)
    MODIFIER_ORDER.forEach { modifier ->
        val latch = keys.latches[modifier] ?: ModifierLatch.OFF
        val state = when (latch) {
            ModifierLatch.OFF -> null
            ModifierLatch.LATCHED -> stringResource(R.string.remote_modifier_latched)
            ModifierLatch.LOCKED -> stringResource(R.string.remote_modifier_locked)
        }
        StripKey(stringResource(modifier.labelRes()), { keys.onModifier(modifier) }, face = modifier.mark() + if (latch == ModifierLatch.LOCKED) "•" else "", on = latch != ModifierLatch.OFF, state = state)
    }
    StripKey(stringResource(R.string.remote_arrow_left), { keys.onKey(LEFT, 0L) }, icon = SessionIcons.left)
    StripKey(stringResource(R.string.remote_arrow_up), { keys.onKey(UP, 0L) }, icon = SessionIcons.up)
    StripKey(stringResource(R.string.remote_arrow_down), { keys.onKey(DOWN, 0L) }, icon = SessionIcons.down)
    StripKey(stringResource(R.string.remote_arrow_right), { keys.onKey(RIGHT, 0L) }, icon = SessionIcons.right)
    KeyStrip.navigation.forEach { StripKey(stringResource(it.nameRes()), { keys.onKey(it.keyCode, 0L) }, face = it.face) }
}

private fun KeyStripMode.icon(): ImageVector? = when (this) {
    KeyStripMode.KEYS -> AppIcons.command
    KeyStripMode.SHORTCUTS -> Icons.Outlined.Bolt
    KeyStripMode.FUNCTION_KEYS -> null
}

/** The function-key mode has no glyph that reads as such, so its switch says "Fn". */
private fun KeyStripMode.face(): String? = if (this == KeyStripMode.FUNCTION_KEYS) "Fn" else null

private fun KeyStripMode.nameRes(): Int = when (this) {
    KeyStripMode.KEYS -> R.string.key_strip_keys
    KeyStripMode.SHORTCUTS -> R.string.remote_dock_shortcuts
    KeyStripMode.FUNCTION_KEYS -> R.string.remote_function_keys
}

private fun KeyStrip.Named.nameRes(): Int = when (keyCode) {
    KeyStrip.HOME -> R.string.key_strip_home
    KeyStrip.END -> R.string.key_strip_end
    KeyStrip.PAGE_UP -> R.string.key_strip_page_up
    else -> R.string.key_strip_page_down
}

/** One small key of the keyboard card. The filled one is white, the way the phone marks the key that closes the keyboard. */
@Composable
internal fun CompactKey(icon: ImageVector, label: String, onClick: () -> Unit, filled: Boolean = false, large: Boolean = false) {
    Box(
        Modifier
            .size(width = if (large) 54.dp else 40.dp, height = if (large) 42.dp else 32.dp)
            .clip(CompactKeyShape)
            .background(if (filled) PeeringColors.ink else PeeringColors.ink.copy(alpha = 0.1f))
            .tappable(onClick)
            .semantics { contentDescription = label },
        contentAlignment = Alignment.Center,
    ) {
        Icon(icon, contentDescription = null, tint = if (filled) PeeringColors.onInk else PeeringColors.ink, modifier = Modifier.size(if (large) 22.dp else 18.dp))
    }
}

internal const val ESCAPE = 53
internal const val TAB = 48
internal const val SPACE = 49
internal const val LEFT = 123
internal const val RIGHT = 124
internal const val DOWN = 125
internal const val UP = 126
