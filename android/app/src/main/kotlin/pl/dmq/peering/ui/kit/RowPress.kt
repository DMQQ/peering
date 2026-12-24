package pl.dmq.peering.ui.kit

import androidx.compose.animation.animateColorAsState
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.heightIn
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.composed
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.dp
import pl.dmq.peering.ui.theme.PeeringColors

/** A row that is one button from edge to edge and lights up under the finger, the light reaching past it on both sides. */
internal fun Modifier.rowPress(onClick: () -> Unit): Modifier = composed {
    val source = remember { MutableInteractionSource() }
    val pressed by source.collectIsPressedAsState()
    val light by animateColorAsState(PeeringColors.ink.copy(alpha = if (pressed) 0.1f else 0f), label = "rowPress")
    heightIn(min = 44.dp)
        .drawBehind {
            val reach = 8.dp.toPx()
            drawRoundRect(light, Offset(-reach, 0f), Size(size.width + 2 * reach, size.height), CornerRadius(12.dp.toPx()))
        }
        .clickable(interactionSource = source, indication = null, role = Role.Button, onClick = onClick)
}
