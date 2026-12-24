package pl.dmq.peering.feature.onboarding

import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.keyframes
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.ArrowForward
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import pl.dmq.peering.ui.kit.pressable
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.PillShape

/** The tour's one button: a white pill with an arrow that keeps pointing onward and a light that passes over it. */
@Composable
internal fun OnboardingButton(title: String, onClick: () -> Unit, modifier: Modifier = Modifier) {
    val moves = rememberMoves()
    val haptics = LocalHapticFeedback.current
    val motion = rememberInfiniteTransition(label = "onward")
    val nudge by motion.animateFloat(0f, if (moves) 5f else 0f, infiniteRepeatable(tween(700, easing = FastOutSlowInEasing), RepeatMode.Reverse), label = "arrow")
    // Across in 1.1 s, then out of sight for the rest of 2.7 s.
    val across by motion.animateFloat(
        0f,
        1f,
        infiniteRepeatable(keyframes { durationMillis = 2_700; 0f at 1_600 using FastOutSlowInEasing; 1f at 2_700 }),
        label = "glint",
    )
    Row(
        modifier
            .defaultMinSize(minWidth = 220.dp, minHeight = 56.dp)
            .pressable(
                onClick = {
                    haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                    onClick()
                },
                enabled = true,
            )
            .clip(PillShape)
            .background(Color.White)
            .drawWithContent {
                drawContent()
                if (!moves) return@drawWithContent
                val width = size.width * 0.35f
                val start = -width + across * (size.width + width)
                drawRect(
                    Brush.horizontalGradient(listOf(Color.Transparent, PeeringColors.accent.copy(alpha = 0.09f), Color.Transparent), start, start + width),
                    topLeft = Offset(start, 0f),
                    size = androidx.compose.ui.geometry.Size(width, size.height),
                )
            }
            .padding(horizontal = 30.dp),
        horizontalArrangement = Arrangement.spacedBy(10.dp, Alignment.CenterHorizontally),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(title, style = PeeringText.body.copy(fontWeight = FontWeight.Bold), color = PeeringColors.onInk)
        Icon(Icons.AutoMirrored.Outlined.ArrowForward, null, tint = PeeringColors.onInk, modifier = Modifier.size(18.dp).graphicsLayer { translationX = nudge.dp.toPx() })
    }
}
