package pl.dmq.peering.feature.connect

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.VectorConverter
import androidx.compose.animation.core.spring
import androidx.compose.foundation.layout.offset
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.onPlaced
import androidx.compose.ui.layout.positionInParent
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.round
import kotlinx.coroutines.launch

/** Slides a row to its new place when the list is reordered, rather than jumping it there. */
@Composable
internal fun Modifier.animatesPlacement(): Modifier {
    val scope = rememberCoroutineScope()
    var target by remember { mutableStateOf<IntOffset?>(null) }
    var animation by remember { mutableStateOf<Animatable<IntOffset, *>?>(null) }
    return onPlaced { target = it.positionInParent().round() }.offset {
        val goal = target ?: return@offset IntOffset.Zero
        val moving = animation ?: Animatable(goal, IntOffset.VectorConverter).also { animation = it }
        if (moving.targetValue != goal) {
            scope.launch { moving.animateTo(goal, spring(stiffness = Spring.StiffnessMediumLow)) }
        }
        moving.value - goal
    }
}
