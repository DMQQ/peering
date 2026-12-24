package pl.dmq.peering.feature.remote

import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.SizeTransform
import androidx.compose.animation.expandVertically
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.shrinkVertically
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import pl.dmq.peering.ui.kit.Motion
import pl.dmq.peering.ui.kit.blockTouches
import pl.dmq.peering.ui.kit.sessionSurface
import pl.dmq.peering.ui.theme.PanelShape

/**
 * A panel over the picture, [maxHeight] tall at most. [connected] is the upright tray, where the panel is the upper half of
 * the dock's surface and draws none of its own. Switching panels only changes what is inside it.
 */
@Composable
fun FloatingPanel(
    panel: SessionPanel?,
    maxHeight: Dp,
    modifier: Modifier = Modifier,
    connected: Boolean = false,
    onClose: () -> Unit,
    content: @Composable (SessionPanel) -> Unit,
) {
    val memory = remember { PanelMemory() }
    val shown = memory.shown(panel)
    AnimatedVisibility(
        visible = panel != null,
        modifier = modifier,
        enter = expandVertically(Motion.spring(IntSize(1, 1)), expandFrom = Alignment.Top) + fadeIn(Motion.fast()),
        exit = shrinkVertically(Motion.spring(IntSize(1, 1)), shrinkTowards = Alignment.Top) + fadeOut(Motion.fast()),
    ) {
        if (shown == null) return@AnimatedVisibility
        val surface = if (connected) {
            Modifier.fillMaxWidth()
        } else {
            Modifier.padding(horizontal = 10.dp).widthIn(max = ChromeMetrics.panelMaxWidth).fillMaxWidth().sessionSurface(PanelShape)
        }
        Box(surface.heightIn(max = maxHeight).clipToBounds().blockTouches()) {
            // The upright trackpad stays up until its button puts it away, so it has no handle to drag.
            DraggablePanel(handle = !(connected && shown == SessionPanel.TRACKPAD), onClose = onClose) {
                AnimatedContent(
                    targetState = shown,
                    transitionSpec = {
                        (fadeIn(Motion.fast()) togetherWith fadeOut(Motion.fast()))
                            .using(SizeTransform(clip = true) { _, _ -> Motion.spring(IntSize(1, 1)) })
                    },
                    label = "panel body",
                ) { which ->
                    Column(Modifier.fillMaxWidth()) { content(which) }
                }
            }
        }
    }
}
