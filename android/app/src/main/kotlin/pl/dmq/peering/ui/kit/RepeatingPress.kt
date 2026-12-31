package pl.dmq.peering.ui.kit

import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.waitForUpOrCancellation
import androidx.compose.runtime.getValue
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Modifier
import androidx.compose.ui.composed
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import kotlin.time.Duration.Companion.milliseconds
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

private val HoldBeforeRepeating = 450.milliseconds
private val RepeatInterval = 80.milliseconds

/** Acts on touch down and keeps acting while held, as a keyboard's own arrows do. A click acts on release. */
internal fun Modifier.repeatingPress(onHeld: (Boolean) -> Unit, onPress: () -> Unit): Modifier = composed {
    val press by rememberUpdatedState(onPress)
    val held by rememberUpdatedState(onHeld)
    val haptics = LocalHapticFeedback.current
    val scope = rememberCoroutineScope()
    pointerInput(Unit) {
        awaitEachGesture {
            awaitFirstDown().consume()
            haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
            held(true)
            press()
            val repeats = scope.launch {
                delay(HoldBeforeRepeating)
                while (true) {
                    press()
                    delay(RepeatInterval)
                }
            }
            try {
                waitForUpOrCancellation()
            } finally {
                repeats.cancel()
                held(false)
            }
        }
    }.semantics {
        role = Role.Button
        onClick {
            press()
            true
        }
    }
}
