package pl.dmq.peering.feature.remote

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.spring
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.Orientation
import androidx.compose.foundation.gestures.draggable
import androidx.compose.foundation.gestures.rememberDraggableState
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import kotlin.math.roundToInt
import kotlinx.coroutines.launch
import pl.dmq.peering.R
import pl.dmq.peering.session.screen.panel.PanelDrag
import pl.dmq.peering.ui.kit.tappable
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PillShape

/** A panel's contents under its handle: a tap on the handle closes, a pull follows the finger and closes past a point. */
@Composable
internal fun DraggablePanel(handle: Boolean, onClose: () -> Unit, content: @Composable () -> Unit) {
    val scope = rememberCoroutineScope()
    val density = LocalDensity.current.density
    var travel by remember { mutableFloatStateOf(0f) }
    var height by remember { mutableIntStateOf(0) }
    val offset = remember { Animatable(0f) }
    val label = stringResource(R.string.dock_close_panel)
    Column(
        Modifier.fillMaxWidth().onSizeChanged { height = it.height }.offset { IntOffset(0, offset.value.roundToInt()) },
    ) {
        if (handle) {
            Box(
                Modifier
                    .fillMaxWidth()
                    .height(20.dp)
                    .tappable(onClose)
                    .draggable(
                        rememberDraggableState { delta ->
                            travel += delta
                            scope.launch { offset.snapTo((PanelDrag.offset((travel / density).toDouble()) * density).toFloat()) }
                        },
                        Orientation.Vertical,
                        onDragStarted = { travel = 0f },
                        onDragStopped = { velocity ->
                            if (PanelDrag.closes((travel / density).toDouble(), (velocity / density).toDouble())) {
                                offset.animateTo(height.toFloat(), spring(dampingRatio = 0.9f, stiffness = CLOSE_STIFFNESS))
                                onClose()
                                offset.snapTo(0f)
                            } else {
                                offset.animateTo(0f, spring(dampingRatio = 0.78f, stiffness = RETURN_STIFFNESS))
                            }
                        },
                    )
                    .semantics {
                        role = Role.Button
                        contentDescription = label
                        onClick { onClose(); true }
                    },
                contentAlignment = Alignment.Center,
            ) {
                Box(Modifier.size(38.dp, 5.dp).background(PeeringColors.ink.copy(alpha = 0.32f), PillShape))
            }
        } else {
            Spacer(Modifier.height(10.dp))
        }
        content()
    }
}

/** A spring's stiffness is (2 pi / response) squared: responses of 0.34 and 0.38 seconds. */
private const val CLOSE_STIFFNESS = 342f
private const val RETURN_STIFFNESS = 273f
