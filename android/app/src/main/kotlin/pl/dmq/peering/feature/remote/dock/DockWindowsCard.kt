package pl.dmq.peering.feature.remote.dock

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.scaleOut
import androidx.compose.animation.core.tween
import android.graphics.BitmapFactory
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.coerceIn
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.feature.remote.ApplicationIcon
import pl.dmq.peering.session.screen.dock.AppActionKind
import pl.dmq.peering.ui.kit.PeeringAlert
import pl.dmq.peering.ui.kit.blockTouches
import pl.dmq.peering.ui.kit.sessionSurface
import pl.dmq.peering.ui.kit.tappable
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.PillShape
import pl.dmq.peering.ui.theme.peeringShapes
import pl.dmq.peering.wire.CaptureSourceDescriptor

private val CardWidth = 300.dp
private val Margin = 8.dp

private class Confirmation(val app: DockApp, val action: AppActionKind)

/** Over the dock, for the app whose icon was held: its windows and what can be done to it. [bottom] is the room the dock takes. */
@Composable
internal fun DockWindowsHost(apps: DockApps?, shown: List<DockApp>, card: DockCardState, bottom: Dp, modifier: Modifier = Modifier) {
    var asked by remember { mutableStateOf<Confirmation?>(null) }
    val app = shown.firstOrNull { it.bundleIdentifier == card.shownApp }
    if (apps != null && app != null) {
        LaunchedEffect(app.bundleIdentifier) { apps.refreshThumbnails() }
        Box(Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.5f)).pointerInput(Unit) { detectTapGestures { card.close() } })
    }
    val pick = { picked: DockApp, action: AppActionKind ->
        if (action.isDestructive) asked = Confirmation(picked, action) else apps?.perform(picked, action)
        card.close()
    }
    BoxWithConstraints(modifier.fillMaxSize().padding(bottom = bottom)) {
        val anchor = with(LocalDensity.current) { card.anchorX.toDp() }
        val left = (anchor - CardWidth / 2).coerceIn(Margin, (maxWidth - CardWidth - Margin).coerceAtLeast(Margin))
        val origin = TransformOrigin(((anchor - left) / CardWidth).coerceIn(0f, 1f), 1f)
        AnimatedVisibility(
            visible = app != null,
            modifier = Modifier.align(Alignment.BottomStart).offset(x = left),
            enter = scaleIn(tween(CARD_MILLIS), initialScale = 0.92f, transformOrigin = origin) + fadeIn(tween(CARD_MILLIS)),
            exit = scaleOut(tween(CARD_MILLIS), targetScale = 0.92f, transformOrigin = origin) + fadeOut(tween(CARD_MILLIS)),
        ) {
            val held = remember { mutableStateOf(app) }
            if (app != null) held.value = app
            val current = held.value
            if (current != null && apps != null) {
                card.onPick { pick(current, it) }
                WindowsCard(apps, current, card, onShow = {
                    apps.show(it)
                    card.close()
                }, onPick = { pick(current, it) })
            }
        }
    }
    asked?.let { confirmation -> ConfirmDestructive(confirmation, onDone = { asked = null }) { apps?.perform(confirmation.app, confirmation.action) } }
}

@Composable
private fun WindowsCard(
    apps: DockApps,
    app: DockApp,
    card: DockCardState,
    onShow: (CaptureSourceDescriptor) -> Unit,
    onPick: (AppActionKind) -> Unit,
) {
    val windows = apps.windows(app)
    Column(
        Modifier.width(CardWidth).sessionSurface(peeringShapes.large).blockTouches().padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            ApplicationIcon(app.iconData, 28.dp)
            Text(app.title, style = PeeringText.subheadlineSemibold, color = PeeringColors.ink, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
        if (windows.isEmpty()) {
            Text(stringResource(R.string.dock_no_windows), style = PeeringText.caption, color = PeeringColors.muted)
        } else {
            Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                windows.forEach { window -> WindowTile(window, app) { onShow(window) } }
            }
        }
        ActionRows(apps.actions(app), card, onPick)
    }
}

@Composable
private fun WindowTile(window: CaptureSourceDescriptor, app: DockApp, onClick: () -> Unit) {
    Column(Modifier.width(128.dp).tappable(onClick), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Box(
            Modifier.size(128.dp, 80.dp).clip(peeringShapes.small).background(PeeringColors.ink.copy(alpha = 0.07f)),
            contentAlignment = Alignment.Center,
        ) {
            val preview = window.thumbnail?.jpegData
            if (preview != null) WindowPicture(preview) else ApplicationIcon(app.iconData, 36.dp)
        }
        Text(window.title, style = PeeringText.caption, color = PeeringColors.ink, maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}

@Composable
private fun WindowPicture(jpeg: ByteArray) {
    val image = remember(jpeg) { BitmapFactory.decodeByteArray(jpeg, 0, jpeg.size)?.asImageBitmap() } ?: return
    Image(image, contentDescription = null, modifier = Modifier.fillMaxSize(), contentScale = ContentScale.Fit)
}

@Composable
private fun ActionRows(actions: List<AppActionKind>, card: DockCardState, onPick: (AppActionKind) -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        actions.forEachIndexed { index, action ->
            if (action.isDestructive && (index == 0 || !actions[index - 1].isDestructive)) HorizontalDivider(color = PeeringColors.ink.copy(alpha = 0.14f))
            Box(
                Modifier
                    .fillMaxWidth()
                    .heightIn(min = 40.dp)
                    .onGloballyPositioned { card.offer(action, it.boundsInRoot()) }
                    .clip(PillShape)
                    .background(PeeringColors.ink.copy(alpha = if (card.hovered == action) 0.12f else 0f))
                    .tappable({ onPick(action) })
                    .padding(horizontal = 14.dp),
                contentAlignment = Alignment.CenterStart,
            ) {
                Text(
                    stringResource(action.label()),
                    style = PeeringText.subheadline,
                    color = if (action.isDestructive) PeeringColors.danger else PeeringColors.ink,
                )
            }
        }
    }
}

@Composable
private fun ConfirmDestructive(confirmation: Confirmation, onDone: () -> Unit, onConfirm: () -> Unit) {
    val quits = confirmation.action == AppActionKind.QUIT
    PeeringAlert(
        title = stringResource(if (quits) R.string.dock_quit_title else R.string.dock_close_all_title, confirmation.app.title),
        message = stringResource(R.string.dock_save_first_mac),
        confirm = stringResource(if (quits) R.string.dock_quit else R.string.dock_close),
        onConfirm = {
            onDone()
            onConfirm()
        },
        cancel = stringResource(R.string.settings_cancel),
        onCancel = onDone,
        destructive = true,
    )
}

private fun AppActionKind.label(): Int = when (this) {
    AppActionKind.BRING_UP -> R.string.dock_bring_up
    AppActionKind.OPEN -> R.string.dock_app_open
    AppActionKind.NEW_WINDOW -> R.string.sources_new_window
    AppActionKind.CLOSE_WINDOWS -> R.string.dock_close_all_windows
    AppActionKind.QUIT -> R.string.dock_quit_app
}

private const val CARD_MILLIS = 220
