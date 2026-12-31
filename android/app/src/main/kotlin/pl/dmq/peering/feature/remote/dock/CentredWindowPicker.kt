package pl.dmq.peering.feature.remote.dock

import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.scaleOut
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.pointer.pointerInput
import pl.dmq.peering.feature.remote.ChromeMetrics
import pl.dmq.peering.session.screen.dock.AppActionKind

/** The dock's window card in the middle of the screen, for a pick that has no dock icon to stand over. It goes with the session: [ready] false closes it. */
@Composable
internal fun CentredWindowPicker(apps: DockApps, ready: Boolean) {
    val app = apps.windowQuestion()
    var confirming by remember { mutableStateOf<Confirmation?>(null) }
    LaunchedEffect(ready) { if (!ready) apps.dropWindowQuestion() }
    BackHandler(enabled = app != null, onBack = apps::dropWindowQuestion)
    LaunchedEffect(app?.bundleIdentifier) { if (app != null) apps.refreshThumbnails() }
    if (app != null) {
        Box(Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.5f)).pointerInput(Unit) { detectTapGestures { apps.dropWindowQuestion() } })
    }
    Box(Modifier.fillMaxSize().safeDrawingPadding(), contentAlignment = Alignment.Center) {
        AnimatedVisibility(
            visible = app != null,
            enter = scaleIn(tween(CARD_MILLIS), initialScale = 0.92f) + fadeIn(tween(CARD_MILLIS)),
            exit = scaleOut(tween(CARD_MILLIS), targetScale = 0.92f) + fadeOut(tween(CARD_MILLIS)),
        ) {
            val last = remember { mutableStateOf(app) }
            if (app != null) last.value = app
            // Scrolls for a phone held sideways, where the card with its actions is taller than the screen.
            Box(Modifier.verticalScroll(rememberScrollState()).padding(vertical = ChromeMetrics.edgeInset)) {
                last.value?.let { shown ->
                    Question(apps, shown) { action -> confirming = Confirmation(shown, action) }
                }
            }
        }
    }
    confirming?.let { it -> ConfirmDestructive(it.app, it.action, onDone = { confirming = null }) { apps.perform(it.app, it.action) } }
}

@Composable
private fun Question(apps: DockApps, app: DockApp, onConfirm: (AppActionKind) -> Unit) {
    val rows = remember { DockCardState() }
    WindowsCard(
        apps, app, rows,
        onShow = {
            apps.show(it)
            apps.dropWindowQuestion()
        },
        onPick = { action ->
            if (action.isDestructive) onConfirm(action) else apps.perform(app, action)
            apps.dropWindowQuestion()
        },
    )
}
