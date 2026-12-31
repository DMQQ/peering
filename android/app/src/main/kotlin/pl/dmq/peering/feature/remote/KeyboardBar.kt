package pl.dmq.peering.feature.remote

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Bolt
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.MutableState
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
import pl.dmq.peering.feature.remote.search.icon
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
    val windowsHost: Boolean = false,
)

/**
 * The card above the system keyboard: Done and Return stay put at its ends, and dictate, the mode switch and the keys of
 * that mode scroll between them. The dock is behind the keyboard, so these are the keys a phone keyboard lacks.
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
    KeyStripRow(keys.onHide, keys.onEnter) {
        StripKey(stringResource(R.string.dictation_start), { keys.dictation.start(keys.onDictated) }, icon = SessionIcons.microphone)
        StripKey(stringResource(mode.next.nameRes()), { mode = mode.next }, icon = mode.next.icon(), mark = mode.next.mark())
        KeyStripRule()
        when (mode) {
            KeyStripMode.KEYS -> KeysMode(keys)
            KeyStripMode.SHORTCUTS -> ShortcutsMode(keys)
            KeyStripMode.FUNCTION_KEYS -> FunctionKey.entries.forEach { StripKey(it.name, { keys.onKey(it.macKeyCode, 0L) }) }
        }
    }
}

@Composable
private fun ShortcutsMode(keys: KeyboardKeys) {
    val suggested = suggestedKeys(keys.suggestions).map { StripShortcut(it.title, it.icon, it.keyCode, it.modifiers) }
    val general = KeyStrip.shortcuts.map { StripShortcut(stringResource(it.titleRes), it.symbol.icon(), it.keyCode, it.modifiers) }
    val ordered = ShortcutSuggestions.ordered(suggested, general) { it.keyCode to it.modifiers }
    ordered.forEachIndexed { index, shortcut ->
        StripKey(shortcut.title, { keys.onKey(shortcut.keyCode, shortcut.modifiers) }, icon = shortcut.icon, suggested = index < suggested.size)
    }
}

private class StripShortcut(val title: String, val icon: ImageVector, val keyCode: Int, val modifiers: Long)

@Composable
private fun KeysMode(keys: KeyboardKeys) {
    StripKey(stringResource(R.string.remote_key_escape_short), { keys.onKey(ESCAPE, 0L) }, icon = SessionIcons.escape, name = stringResource(R.string.remote_key_escape))
    StripKey(stringResource(R.string.remote_key_tab), { keys.onKey(TAB, 0L) }, icon = SessionIcons.tab)
    MODIFIER_ORDER.forEach { ModifierStripKey(it, keys) }
    ArrowsStripKey { keys.onKey(it.keyCode, 0L) }
    KeyStrip.navigation.forEach { StripKey(stringResource(it.titleRes), { keys.onKey(it.keyCode, 0L) }, icon = it.icon) }
}

@Composable
private fun ModifierStripKey(modifier: StickyModifier, keys: KeyboardKeys) {
    val name = modifier.nameOn(keys.windowsHost) ?: return
    val latch = keys.latches[modifier] ?: ModifierLatch.OFF
    val state = when (latch) {
        ModifierLatch.OFF -> null
        ModifierLatch.LATCHED -> stringResource(R.string.remote_modifier_latched)
        ModifierLatch.LOCKED -> stringResource(R.string.remote_modifier_locked)
    }
    StripKey(
        if (latch == ModifierLatch.LOCKED) "$name•" else name,
        { keys.onModifier(modifier) },
        mark = modifier.mark().takeUnless { keys.windowsHost },
        name = name,
        on = latch != ModifierLatch.OFF,
        state = state,
    )
}

private fun KeyStripMode.icon(): ImageVector? = when (this) {
    KeyStripMode.KEYS -> AppIcons.command
    KeyStripMode.SHORTCUTS -> Icons.Outlined.Bolt
    KeyStripMode.FUNCTION_KEYS -> null
}

private fun KeyStripMode.mark(): String? = if (this == KeyStripMode.FUNCTION_KEYS) "ƒ" else null

private fun KeyStripMode.nameRes(): Int = when (this) {
    KeyStripMode.KEYS -> R.string.key_strip_keys
    KeyStripMode.SHORTCUTS -> R.string.remote_dock_shortcuts
    KeyStripMode.FUNCTION_KEYS -> R.string.remote_function_keys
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
internal const val UP = 126
