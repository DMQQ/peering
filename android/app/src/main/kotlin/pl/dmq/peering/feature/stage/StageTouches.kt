package pl.dmq.peering.feature.stage

import androidx.compose.ui.Modifier
import androidx.compose.ui.input.pointer.pointerInput

/** Takes every touch, so nothing reaches the picture underneath while a stage covers it. */
internal fun Modifier.consumeTouches(): Modifier = pointerInput(Unit) {
    awaitPointerEventScope {
        while (true) awaitPointerEvent().changes.forEach { it.consume() }
    }
}
