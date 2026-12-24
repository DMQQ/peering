package pl.dmq.peering.ui.kit

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlin.math.roundToInt
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText

/**
 * Steps the computer's screen larger or back. Each step is a display mode switch there, so the value is sent when the
 * thumb is lifted: sent while dragging, the answer moved the thumb under the finger.
 */
@Composable
fun ScreenScaleSlider(
    steps: Int,
    current: Int,
    label: String,
    onCommit: (Int) -> Unit,
    modifier: Modifier = Modifier,
    onHoldingChange: ((Boolean) -> Unit)? = null,
) {
    var dragged by remember { mutableStateOf<Float?>(null) }
    val haptics = LocalHapticFeedback.current
    Row(modifier, verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        Text("A", style = PeeringText.caption.copy(fontSize = 12.sp), color = PeeringColors.muted)
        Slider(
            value = dragged ?: current.toFloat(),
            onValueChange = { value ->
                if (dragged == null) onHoldingChange?.invoke(true)
                if (value.roundToInt() != (dragged ?: current.toFloat()).roundToInt()) {
                    haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                }
                dragged = value
            },
            onValueChangeFinished = {
                val step = dragged?.roundToInt()
                dragged = null
                onHoldingChange?.invoke(false)
                if (step != null && step != current) onCommit(step)
            },
            enabled = steps > 0,
            valueRange = 0f..steps.coerceAtLeast(1).toFloat(),
            steps = (steps - 1).coerceAtLeast(0),
            colors = SliderDefaults.colors(thumbColor = PeeringColors.accent, activeTrackColor = PeeringColors.accent),
            modifier = Modifier.weight(1f).semantics { contentDescription = label },
        )
        Text("A", style = PeeringText.subheadline.copy(fontSize = 20.sp), color = PeeringColors.muted)
    }
}
