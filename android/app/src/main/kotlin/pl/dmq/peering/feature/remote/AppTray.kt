package pl.dmq.peering.feature.remote

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import pl.dmq.peering.R
import pl.dmq.peering.feature.remote.dock.DockApp
import pl.dmq.peering.feature.remote.dock.DockApps
import pl.dmq.peering.feature.remote.dock.ConfirmDestructive
import pl.dmq.peering.feature.remote.dock.label
import pl.dmq.peering.session.screen.dock.AppActionKind
import pl.dmq.peering.feature.remote.dock.PruneWhenDue
import pl.dmq.peering.ui.kit.PeeringMenu
import pl.dmq.peering.ui.kit.PeeringMenuItem
import pl.dmq.peering.ui.kit.PeeringSpinner
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.PillShape
import pl.dmq.peering.ui.theme.peeringShapes

private val IconSize = 46.dp

/** The computer's running apps, one icon each, in the column under the avatar while the phone is sideways. */
@Composable
internal fun AppTray(apps: DockApps, maxHeight: Dp, modifier: Modifier = Modifier) {
    val pending by apps.launches.collectAsState()
    PruneWhenDue(pending, apps::pruneLaunches)
    val running = apps.running()
    if (running.isEmpty()) return
    ControlRail(maxHeight, modifier) { running.forEach { TrayIcon(apps, it) } }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun TrayIcon(apps: DockApps, app: DockApp) {
    var menu by remember { mutableStateOf(false) }
    var asked by remember { mutableStateOf<AppActionKind?>(null) }
    val windows = apps.windows(app)
    Box(
        Modifier
            .padding(2.dp)
            .combinedClickable(onClick = { if (!apps.askWhichWindow(app.bundleIdentifier)) apps.tap(app) }, onLongClick = { menu = true })
            .semantics { contentDescription = app.title },
        contentAlignment = Alignment.Center,
    ) {
        val ring = if (apps.isInView(app)) Modifier.border(3.dp, PeeringColors.accent, peeringShapes.small) else Modifier
        Box(Modifier.size(IconSize).clip(peeringShapes.small).then(ring), contentAlignment = Alignment.Center) {
            ApplicationIcon(app.iconData, IconSize)
            if (apps.isLaunching(app)) PeeringSpinner(size = 18.dp)
        }
        if (windows.size > 1) {
            Box(
                Modifier.align(Alignment.TopEnd).clip(PillShape).background(PeeringColors.accent).widthIn(min = 14.dp).heightIn(min = 14.dp).padding(horizontal = 4.dp),
                contentAlignment = Alignment.Center,
            ) {
                Text("${windows.size}", style = PeeringText.caption2.copy(fontSize = 9.sp, fontWeight = FontWeight.Bold), color = PeeringColors.onInk)
            }
        }
        TrayMenu(apps, app, menu, onAsk = { asked = it }) { menu = false }
    }
    asked?.let { action -> ConfirmDestructive(app, action, onDone = { asked = null }) { apps.perform(app, action) } }
}

@Composable
private fun TrayMenu(apps: DockApps, app: DockApp, expanded: Boolean, onAsk: (AppActionKind) -> Unit, onDismiss: () -> Unit) {
    PeeringMenu(expanded = expanded, onDismiss = onDismiss) {
        Text(app.title, style = PeeringText.captionSemibold, color = PeeringColors.muted, modifier = Modifier.padding(horizontal = 16.dp, vertical = 8.dp))
        val windows = apps.windows(app)
        if (windows.isEmpty()) {
            Text(stringResource(R.string.session_no_windows_open), style = PeeringText.caption, color = PeeringColors.muted, modifier = Modifier.padding(horizontal = 16.dp, vertical = 8.dp))
        }
        windows.forEach { window ->
            PeeringMenuItem(title = window.title, onClick = {
                onDismiss()
                apps.show(window)
            })
        }
        apps.actions(app).forEach { action ->
            PeeringMenuItem(title = stringResource(action.label()), destructive = action.isDestructive, onClick = {
                onDismiss()
                if (action.isDestructive) onAsk(action) else apps.perform(app, action)
            })
        }
    }
}
