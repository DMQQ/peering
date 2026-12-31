package pl.dmq.peering.feature.remote

import android.view.HapticFeedbackConstants
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.scale
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import pl.dmq.peering.R
import pl.dmq.peering.ui.theme.ChipKeyShape
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText

/** The order the phone draws the latching modifiers in, with the mark each carries. */
internal val MODIFIER_ORDER: List<StickyModifier> =
    listOf(StickyModifier.COMMAND, StickyModifier.SHIFT, StickyModifier.OPTION, StickyModifier.CONTROL)

internal fun StickyModifier.mark(): String = when (this) {
    StickyModifier.COMMAND -> "⌘"
    StickyModifier.SHIFT -> "⇧"
    StickyModifier.OPTION -> "⌥"
    StickyModifier.CONTROL -> "⌃"
}

internal fun StickyModifier.labelRes(): Int = when (this) {
    StickyModifier.SHIFT -> R.string.remote_modifier_shift
    StickyModifier.CONTROL -> R.string.remote_modifier_control
    StickyModifier.OPTION -> R.string.remote_modifier_option
    StickyModifier.COMMAND -> R.string.remote_modifier_command
}

/** A Windows host reads Command as Ctrl and Option as Alt, and Control is the same key as Ctrl, so it has none. */
private fun StickyModifier.windowsName(): String? = when (this) {
    StickyModifier.COMMAND -> "Ctrl"
    StickyModifier.SHIFT -> "Shift"
    StickyModifier.OPTION -> "Alt"
    StickyModifier.CONTROL -> null
}

/** What the key is called on that keyboard, or null where it has no such key. */
@Composable
internal fun StickyModifier.nameOn(windowsHost: Boolean): String? = if (windowsHost) windowsName() else stringResource(labelRes())

/** The modifiers as large keys: tap one to latch it, or hold it with one finger while another presses keys. */
@Composable
internal fun ModifierBar(
    latches: Map<StickyModifier, ModifierLatch>,
    windowsHost: Boolean,
    onPress: (StickyModifier) -> Unit,
    onLift: (StickyModifier) -> Unit,
    modifier: Modifier = Modifier,
) {
    Row(modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        MODIFIER_ORDER.filter { !windowsHost || it.windowsName() != null }.forEach { key ->
            ModifierKey(key, latches[key] ?: ModifierLatch.OFF, windowsHost, { onPress(key) }, { onLift(key) })
        }
    }
}

@Composable
private fun RowScope.ModifierKey(key: StickyModifier, latch: ModifierLatch, windowsHost: Boolean, onPress: () -> Unit, onLift: () -> Unit) {
    val state = when (latch) {
        ModifierLatch.OFF -> null
        ModifierLatch.LATCHED -> stringResource(R.string.remote_modifier_latched)
        ModifierLatch.LOCKED -> stringResource(R.string.remote_modifier_locked)
    }
    val name = key.nameOn(windowsHost).orEmpty()
    var isPressed by remember { mutableStateOf(false) }
    val scale by animateFloatAsState(if (isPressed) 0.92f else 1f, tween(100), label = "modifier")
    Column(
        Modifier
            .weight(1f)
            .heightIn(min = 44.dp)
            .scale(scale)
            .clip(ChipKeyShape)
            .background(if (latch == ModifierLatch.OFF) PeeringColors.ink.copy(alpha = 0.1f) else PeeringColors.accent)
            .holdable(onPress = { isPressed = true; onPress() }, onLift = { isPressed = false; onLift() })
            .clearAndSetSemantics {
                contentDescription = name
                role = Role.Button
                selected = latch != ModifierLatch.OFF
                if (state != null) stateDescription = state
                onClick { onPress(); onLift(); true }
            },
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center,
    ) {
        val mark = if (windowsHost) name else key.mark()
        Text(mark + if (latch == ModifierLatch.LOCKED) "•" else "", style = PeeringText.body.copy(fontSize = if (windowsHost) 17.sp else 16.sp), color = PeeringColors.ink, maxLines = 1)
        if (!windowsHost) Text(name, style = PeeringText.caption2.copy(fontSize = 9.sp), color = PeeringColors.ink.copy(alpha = 0.7f), maxLines = 1)
    }
}

/** Down and up of one finger, wherever it wanders. A gesture cut short still lifts, so a modifier is never left held. */
@Composable
private fun Modifier.holdable(onPress: () -> Unit, onLift: () -> Unit): Modifier {
    val view = LocalView.current
    val press by rememberUpdatedState(onPress)
    val lift by rememberUpdatedState(onLift)
    return pointerInput(Unit) {
        awaitEachGesture {
            val finger = awaitFirstDown()
            finger.consume()
            view.performHapticFeedback(HapticFeedbackConstants.KEYBOARD_TAP)
            press()
            try {
                do {
                    val change = awaitPointerEvent().changes.firstOrNull { it.id == finger.id }
                    change?.consume()
                } while (change?.pressed == true)
            } finally {
                lift()
            }
        }
    }
}
