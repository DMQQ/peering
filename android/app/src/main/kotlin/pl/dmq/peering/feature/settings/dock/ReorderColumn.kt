package pl.dmq.peering.feature.settings.dock

import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.DragHandle
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.compose.ui.zIndex
import pl.dmq.peering.R
import pl.dmq.peering.session.screen.dock.dragTarget
import pl.dmq.peering.ui.theme.PeeringColors

/** Rows of one height that are reordered by dragging the handle at the start of each. */
@Composable
internal fun <T> ReorderColumn(items: List<T>, id: (T) -> String, onMove: (from: Int, to: Int) -> Unit, row: @Composable (T) -> Unit) {
    val drag = remember { RowDrag() }
    val rowPixels = with(LocalDensity.current) { ROW_HEIGHT.toPx() }
    val from = items.indexOfFirst { id(it) == drag.id }
    val to = dragTarget(from, drag.offset / rowPixels, items.size)
    Column(Modifier.fillMaxWidth()) {
        items.forEachIndexed { index, item ->
            key(id(item)) {
                val shift = when {
                    from < 0 -> 0f
                    index == from -> drag.offset
                    index in (from + 1)..to -> -rowPixels
                    index in to until from -> rowPixels
                    else -> 0f
                }
                Row(
                    Modifier.fillMaxWidth().height(ROW_HEIGHT).zIndex(if (index == from) 1f else 0f).graphicsLayer { translationY = shift },
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    DragHandle(id(item), drag, onDrop = { onMove(from, to) }, moves = moveActions(index, items.size, onMove))
                    Box(Modifier.weight(1f)) { row(item) }
                }
            }
        }
    }
}

private class RowDrag {
    var id by mutableStateOf<String?>(null)
    var offset by mutableFloatStateOf(0f)

    fun end() {
        id = null
        offset = 0f
    }
}

@Composable
private fun DragHandle(id: String, drag: RowDrag, onDrop: () -> Unit, moves: List<CustomAccessibilityAction>) {
    val drop by rememberUpdatedState(onDrop)
    Icon(
        Icons.Outlined.DragHandle,
        contentDescription = null,
        tint = PeeringColors.tertiary,
        modifier = Modifier
            .pointerInput(id) {
                detectDragGestures(
                    onDragStart = { drag.id = id },
                    onDragEnd = {
                        drop()
                        drag.end()
                    },
                    onDragCancel = drag::end,
                ) { change, amount ->
                    change.consume()
                    drag.offset += amount.y
                }
            }
            .semantics { customActions = moves }
            .padding(end = 10.dp, top = 10.dp, bottom = 10.dp)
            .size(20.dp),
    )
}

/** Dragging is out of reach for a screen reader, which moves a row by these instead. */
@Composable
private fun moveActions(index: Int, count: Int, onMove: (Int, Int) -> Unit): List<CustomAccessibilityAction> {
    val up = stringResource(R.string.dock_editor_move_up)
    val down = stringResource(R.string.dock_editor_move_down)
    return listOfNotNull(
        CustomAccessibilityAction(up) { onMove(index, index - 1).let { true } }.takeIf { index > 0 },
        CustomAccessibilityAction(down) { onMove(index, index + 1).let { true } }.takeIf { index < count - 1 },
    )
}

private val ROW_HEIGHT = 52.dp
