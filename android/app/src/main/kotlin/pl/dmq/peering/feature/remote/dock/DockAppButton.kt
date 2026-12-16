package pl.dmq.peering.feature.remote.dock

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.delay
import pl.dmq.peering.R
import pl.dmq.peering.feature.remote.ApplicationIcon
import pl.dmq.peering.feature.remote.ChromeMetrics
import pl.dmq.peering.ui.kit.PeeringSpinner
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.peeringShapes

/** The Mac's apps the dock offers, or null where there is nothing to offer them from (a host with no Dock, a screen without a session). */
internal val LocalDockApps = compositionLocalOf<DockApps?> { null }

private val IconSize = 34.dp

/**
 * One of the Mac's apps in the dock: its icon with a dot under it while it runs, a ring while it is the picture, and a
 * spinner over it until the Mac has it in view. A tap opens it, or gives the whole screen back when it is already in view;
 * a long press opens the menu.
 */
@OptIn(ExperimentalFoundationApi::class)
@Composable
internal fun DockAppButton(apps: DockApps, app: DockApp, modifier: Modifier = Modifier) {
    val pending by apps.launches.collectAsState()
    PruneWhenDue(pending, apps::pruneLaunches)
    val launching = apps.isLaunching(app)
    val inView = apps.isInView(app)
    val haptics = LocalHapticFeedback.current
    var menuOpen by remember { mutableStateOf(false) }
    val state = when {
        launching -> stringResource(R.string.dock_app_opening)
        app.isRunning -> stringResource(R.string.dock_app_is_open)
        else -> null
    }
    Box(
        modifier
            .clip(peeringShapes.small)
            .combinedClickable(
                enabled = !launching || inView,
                onClick = {
                    haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                    apps.tap(app)
                },
                onLongClick = {
                    haptics.performHapticFeedback(HapticFeedbackType.LongPress)
                    menuOpen = true
                },
            )
            .semantics {
                role = Role.Button
                selected = inView
                contentDescription = app.title
                state?.let { stateDescription = it }
            },
        contentAlignment = Alignment.Center,
    ) {
        Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(3.dp, Alignment.CenterVertically)) {
            Box(
                Modifier.size(IconSize).clip(peeringShapes.extraSmall).then(if (inView) Modifier.border(2.dp, PeeringColors.accent, peeringShapes.extraSmall) else Modifier),
                contentAlignment = Alignment.Center,
            ) {
                ApplicationIcon(app.iconData, IconSize)
                if (launching) LaunchOverlay()
            }
            Box(Modifier.size(4.dp).background(if (app.isRunning) PeeringColors.ink.copy(alpha = 0.75f) else Color.Transparent, CircleShape))
        }
        DockAppMenu(apps, app, menuOpen) { menuOpen = false }
    }
}

@Composable
private fun LaunchOverlay() {
    Box(Modifier.fillMaxSize().background(PeeringColors.onInk.copy(alpha = 0.5f)), contentAlignment = Alignment.Center) {
        PeeringSpinner(size = 18.dp)
    }
}

@Composable
private fun DockAppMenu(apps: DockApps, app: DockApp, expanded: Boolean, onDismiss: () -> Unit) {
    DropdownMenu(expanded, onDismiss, containerColor = PeeringColors.containerHighest) {
        apps.menu(app).forEach { action ->
            DropdownMenuItem(
                text = { Text(stringResource(action.label()), color = if (action.destroys) PeeringColors.danger else PeeringColors.ink) },
                onClick = {
                    onDismiss()
                    apps.perform(app, action)
                },
            )
        }
    }
}

private fun DockAppAction.label(): Int = when (this) {
    DockAppAction.NewWindow -> R.string.sources_new_window
    DockAppAction.Open -> R.string.dock_app_open
    is DockAppAction.Minimise -> R.string.dock_app_minimise
    is DockAppAction.Close -> R.string.dock_app_close
    DockAppAction.KillApp -> R.string.dock_app_kill
}

private val DockAppAction.destroys: Boolean get() = this is DockAppAction.Close || this == DockAppAction.KillApp

/** Forgets a launch that was never answered once its time is up, which is also what makes a spinner look again and stop. */
@Composable
internal fun PruneWhenDue(pending: PendingLaunches?, prune: () -> Unit) {
    LaunchedEffect(pending) {
        if (pending != null && !pending.isEmpty) {
            delay(((PendingLaunches.TIMEOUT_SECONDS + PRUNE_SLACK_SECONDS) * MILLIS).toLong())
            prune()
        }
    }
}

private const val PRUNE_SLACK_SECONDS = 0.2
private const val MILLIS = 1000
