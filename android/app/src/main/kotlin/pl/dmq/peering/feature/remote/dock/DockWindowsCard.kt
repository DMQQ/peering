package pl.dmq.peering.feature.remote.dock

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.scaleOut
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.coerceIn
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.session.screen.dock.AppActionKind
import pl.dmq.peering.ui.kit.PeeringAlert

private val Margin = 8.dp

internal class Confirmation(val app: DockApp, val action: AppActionKind)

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
        val left = (anchor - WindowsCardWidth / 2).coerceIn(Margin, (maxWidth - WindowsCardWidth - Margin).coerceAtLeast(Margin))
        val origin = TransformOrigin(((anchor - left) / WindowsCardWidth).coerceIn(0f, 1f), 1f)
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
    asked?.let { it -> ConfirmDestructive(it.app, it.action, onDone = { asked = null }) { apps?.perform(it.app, it.action) } }
}

@Composable
internal fun ConfirmDestructive(app: DockApp, action: AppActionKind, onDone: () -> Unit, onConfirm: () -> Unit) {
    val quits = action == AppActionKind.QUIT
    PeeringAlert(
        title = stringResource(if (quits) R.string.dock_quit_title else R.string.dock_close_all_title, app.title),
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

internal fun AppActionKind.label(): Int = when (this) {
    AppActionKind.BACK_TO_DESKTOP -> R.string.dock_back_to_desktop
    AppActionKind.BRING_UP -> R.string.dock_bring_up
    AppActionKind.OPEN -> R.string.dock_app_open
    AppActionKind.NEW_WINDOW -> R.string.sources_new_window
    AppActionKind.CLOSE_WINDOWS -> R.string.dock_close_all_windows
    AppActionKind.QUIT -> R.string.dock_quit_app
}

internal const val CARD_MILLIS = 220
