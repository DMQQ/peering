package pl.dmq.peering.feature.remote

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.border
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import pl.dmq.peering.R
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.theme.ControlTileShape
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText

private const val HOLD_MILLIS = 500

/** The finish is shown before the session ends, so the press reads as having landed. */
private const val FINISH_MILLIS = 450L

/** Held, not tapped, because a stray thumb lands on the card. A screen reader's activation disconnects directly. */
@Composable
internal fun HoldToDisconnect(onDisconnect: () -> Unit, modifier: Modifier = Modifier) {
    val progress = remember { Animatable(0f) }
    var holding by remember { mutableStateOf(false) }
    var done by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    val haptics = LocalHapticFeedback.current
    val finish = {
        if (!done) {
            done = true
            haptics.performHapticFeedback(HapticFeedbackType.LongPress)
            scope.launch {
                progress.snapTo(1f)
                delay(FINISH_MILLIS)
                onDisconnect()
            }
        }
    }
    val label = stringResource(
        when {
            done -> R.string.session_disconnecting
            holding -> R.string.session_keep_holding
            else -> R.string.session_hold_disconnect
        },
    )
    val name = stringResource(R.string.session_disconnect)
    val shape = ControlTileShape
    Row(
        modifier.fillMaxWidth().height(46.dp).clip(shape)
            .background(PeeringColors.danger.copy(alpha = 0.12f))
            .drawBehind { drawRect(PeeringColors.danger, size = Size(size.width * progress.value, size.height)) }
            .border((1 + progress.value).dp, PeeringColors.danger.copy(alpha = 0.35f + 0.65f * progress.value), shape)
            .pointerInput(Unit) {
                detectTapGestures(onPress = {
                    holding = true
                    val fill = scope.launch {
                        progress.animateTo(1f, tween(HOLD_MILLIS, easing = LinearEasing))
                        finish()
                    }
                    tryAwaitRelease()
                    holding = false
                    if (!done) {
                        fill.cancel()
                        progress.animateTo(0f, tween(250))
                    }
                })
            }
            .clearAndSetSemantics {
                contentDescription = name
                role = Role.Button
                onClick {
                    finish()
                    true
                }
            },
        horizontalArrangement = Arrangement.spacedBy(8.dp, Alignment.CenterHorizontally),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        val tint = if (holding || done) PeeringColors.ink else PeeringColors.danger
        Icon(if (done) AppIcons.check else AppIcons.power, contentDescription = null, tint = tint, modifier = Modifier.size(16.dp))
        Text(label, style = PeeringText.subheadlineSemibold, color = tint)
    }
}
