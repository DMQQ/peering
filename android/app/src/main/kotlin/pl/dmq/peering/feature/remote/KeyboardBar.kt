package pl.dmq.peering.feature.remote

import androidx.compose.foundation.background
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Bolt
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import pl.dmq.peering.R
import pl.dmq.peering.feature.remote.dictation.DictationNotice
import pl.dmq.peering.feature.remote.dictation.DictationOverlay
import pl.dmq.peering.feature.remote.dictation.VoiceDictation
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.SessionIcons
import pl.dmq.peering.ui.kit.blockTouches
import pl.dmq.peering.ui.kit.sessionSurface
import pl.dmq.peering.ui.kit.tappable
import pl.dmq.peering.ui.theme.CompactKeyShape
import pl.dmq.peering.ui.theme.KeyboardBarShape
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText

/** What the keys under the keyboard send. Each key goes through the presenter so a latched modifier applies and is released. */
class KeyboardKeys(
    val latches: Map<StickyModifier, ModifierLatch>,
    val onHide: () -> Unit,
    val onModifier: (StickyModifier) -> Unit,
    val onKey: (Int, Long) -> Unit,
    val onEnter: () -> Unit,
    val onDelete: () -> Unit,
    val dictation: VoiceDictation,
    val onDictated: (String) -> Unit,
)

/**
 * The card above the system keyboard, as the iPhone draws it: one scrolling row that opens with the keys that hide the
 * keyboard, dictate and switch the row between the Mac's keys, its shortcuts and F1 to F12. The dock and the pointer are
 * behind the keyboard, so these are the keys a phone keyboard lacks.
 */
@Composable
fun KeyboardBar(keys: KeyboardKeys, modifier: Modifier = Modifier, landscape: Boolean = false) {
    DisposableEffect(keys.dictation) { onDispose(keys.dictation::cancel) }
    var mode by rememberSaveable { mutableStateOf(KeyStripMode.KEYS) }
    Box(
        modifier = modifier.fillMaxWidth().sessionSurface(KeyboardBarShape).blockTouches().padding(horizontal = 4.dp, vertical = if (landscape) 8.dp else 10.dp),
        contentAlignment = Alignment.CenterStart,
    ) {
        when (keys.dictation.state) {
            VoiceDictation.State.Listening, VoiceDictation.State.Finishing -> DictationOverlay(keys.dictation)
            VoiceDictation.State.Denied -> DictationNotice(denied = true, dismiss = keys.dictation::dismissMessage)
            VoiceDictation.State.Unavailable -> DictationNotice(denied = false, dismiss = keys.dictation::dismissMessage)
            VoiceDictation.State.Idle -> StripRow(keys, mode) { mode = it }
        }
    }
}

/** Hide, dictate and the mode switch, a divider, then the keys of the current mode, all scrolling together. */
@Composable
private fun StripRow(keys: KeyboardKeys, mode: KeyStripMode, onMode: (KeyStripMode) -> Unit) {
    Row(
        Modifier.horizontalScroll(rememberScrollState()).padding(horizontal = 6.dp),
        horizontalArrangement = Arrangement.spacedBy(6.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        StripKey(stringResource(R.string.remote_keyboard_hide), keys.onHide, icon = SessionIcons.hideKeyboard)
        StripKey(stringResource(R.string.dictation_start), { keys.dictation.start(keys.onDictated) }, icon = SessionIcons.microphone)
        StripKey(stringResource(mode.next.nameRes()), { onMode(mode.next) }, icon = mode.next.icon(), face = mode.next.face())
        Box(Modifier.width(1.dp).height(24.dp).background(PeeringColors.ink.copy(alpha = 0.2f)))
        when (mode) {
            KeyStripMode.KEYS -> KeysMode(keys)
            KeyStripMode.SHORTCUTS -> KeyStrip.shortcuts.forEach { StripKey(it.label, { keys.onKey(it.keyCode, it.modifiers) }, face = it.label) }
            KeyStripMode.FUNCTION_KEYS -> FunctionKey.entries.forEach { StripKey(it.name, { keys.onKey(it.macKeyCode, 0L) }, face = it.name) }
        }
    }
}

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
    StripKey(stringResource(R.string.remote_key_delete), keys.onDelete, icon = SessionIcons.delete)
    StripKey(stringResource(R.string.remote_key_enter), keys.onEnter, icon = SessionIcons.enter)
}

/**
 * One key of the strip: all the same height and look, a word or a glyph on a faint fill, the accent when it is on. A
 * plain click, so the row's scrolling cancels it and a key does not fire when the row is dragged.
 */
@Composable
private fun StripKey(name: String, onClick: () -> Unit, icon: ImageVector? = null, face: String? = null, on: Boolean = false, state: String? = null) {
    Box(
        Modifier
            .heightIn(min = STRIP_KEY_SIZE, max = STRIP_KEY_SIZE)
            .widthIn(min = STRIP_KEY_SIZE)
            .clip(CompactKeyShape)
            .background(if (on) PeeringColors.accent else PeeringColors.ink.copy(alpha = 0.1f))
            .tappable(onClick)
            .semantics {
                contentDescription = name
                if (state != null) stateDescription = state
            }
            .padding(horizontal = 12.dp),
        contentAlignment = Alignment.Center,
    ) {
        if (icon != null && face == null) {
            Icon(icon, contentDescription = null, tint = PeeringColors.ink, modifier = Modifier.size(20.dp))
        } else if (face != null) {
            Text(face, style = PeeringText.subheadline.copy(fontSize = 15.sp, fontWeight = FontWeight.SemiBold), color = PeeringColors.ink, maxLines = 1)
        }
    }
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

private val STRIP_KEY_SIZE = 40.dp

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
