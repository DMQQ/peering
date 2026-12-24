package pl.dmq.peering.feature.remote

import android.content.res.Configuration
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.feature.sessionmode.RemoteDockPad
import pl.dmq.peering.feature.sessionmode.TrackpadGestures
import pl.dmq.peering.feature.sessionmode.TrackpadSwipe
import pl.dmq.peering.feature.sessionmode.commands
import pl.dmq.peering.session.screen.pointer.PadPicture
import pl.dmq.peering.session.screen.pointer.PointerDriver
import pl.dmq.peering.session.screen.pointer.TrackpadPad
import pl.dmq.peering.session.screen.viewport.ViewSize
import pl.dmq.peering.ui.kit.SessionIcons
import pl.dmq.peering.ui.kit.sessionSurface
import pl.dmq.peering.ui.kit.tappable
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.PillShape
import pl.dmq.peering.wire.spaces

private val PadHeight = 228.dp
private const val ZOOMED = 1.01

/** The trackpad sheet: the actions a pointer is used with, then the pad, with its own wheel beside it when upright. */
@Composable
internal fun TrackpadPanel(context: PanelContext, modifier: Modifier = Modifier) {
    val landscape = LocalConfiguration.current.orientation == Configuration.ORIENTATION_LANDSCAPE
    val gestures = remember(context.driver, context.canvas) {
        TrackpadGestures(
            TrackpadPad(context.driver, CanvasPadPicture(context.canvas)) { travel ->
                val state = context.model.state.value
                TrackpadSwipe.of(travel.width, travel.height, 0.0)
                    ?.commands(state.catalog?.spaces?.displays?.firstOrNull(), state.sourcesFeatures.desktops)
                    ?.forEach(context.model.commands::send)
            },
        )
    }
    // A lock left on when the sheet goes away would hold the computer's button down.
    DisposableEffect(context.driver) { onDispose(context.driver::releaseDragLock) }
    Column(
        modifier.fillMaxWidth().padding(start = 10.dp, end = 10.dp, bottom = 10.dp),
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        TrackpadActions(context.driver, context.actions)
        Row(horizontalArrangement = Arrangement.spacedBy(ChromeMetrics.panelGap)) {
            if (!landscape) {
                ScrollWheel(context.canvas::wheel, stringResource(R.string.session_scroll_computer), height = PadHeight, outlined = true)
            }
            RemoteDockPad(gestures, Modifier.weight(1f).height(PadHeight))
        }
    }
}

private class CanvasPadPicture(private val canvas: RemoteCanvasPresenter) : PadPicture {
    override val isZoomed: Boolean get() = canvas.state.value.zoom > ZOOMED

    override fun pan(by: ViewSize) = canvas.panPicture(by)

    override fun zoom(factor: Double) = canvas.zoomPicture(factor, canvas.pointerAnchor())

    override fun endZoom() = canvas.endZoom()
}

@Composable
private fun TrackpadActions(driver: PointerDriver, actions: RemoteActions) {
    var locked by remember { mutableStateOf(driver.isDragLocked) }
    Row(
        Modifier.fillMaxWidth().clip(PillShape).horizontalScroll(rememberScrollState()),
        horizontalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        PadAction(SessionIcons.pointerArrow, stringResource(R.string.session_dragging), locked) {
            driver.toggleDragLock()
            locked = driver.isDragLocked
        }
        PadAction(SessionIcons.tab, stringResource(R.string.remote_key_tab)) { actions.sendKey(TAB, 0L) }
        PadAction(SessionIcons.enter, stringResource(R.string.remote_key_enter)) { actions.sendKey(ENTER_KEY, 0L) }
        QuickActions.defaults.filter { it.id in PAD_EDITS }.forEach { edit ->
            PadAction(null, stringResource(editLabel(edit.id))) { actions.sendKey(edit.keyCode, edit.modifiers) }
        }
    }
}

/** Dragging takes the state blue while the button is held. */
@Composable
private fun PadAction(icon: ImageVector?, title: String, selected: Boolean = false, onClick: () -> Unit) {
    Box(
        Modifier
            .heightIn(min = 40.dp)
            .sessionSurface(PillShape)
            .tappable(onClick)
            .semantics { this.selected = selected },
        contentAlignment = Alignment.Center,
    ) {
        Row(
            Modifier.padding(horizontal = 18.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(5.dp),
        ) {
            val tint = if (selected) PeeringColors.accent else PeeringColors.ink
            icon?.let { Icon(it, contentDescription = null, tint = tint, modifier = Modifier.size(14.dp)) }
            Text(title, style = PeeringText.captionSemibold, color = tint, maxLines = 1)
        }
    }
}

private fun editLabel(id: String): Int = when (id) {
    "copy" -> R.string.dock_shortcut_copy
    "paste" -> R.string.dock_shortcut_paste
    else -> R.string.dock_shortcut_undo
}

private val PAD_EDITS = setOf("copy", "paste", "undo")
private const val ENTER_KEY = 36
