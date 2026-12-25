package pl.dmq.peering.feature.remote

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.animateContentSize
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.widthIn
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.foundation.background
import pl.dmq.peering.R
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.Motion
import pl.dmq.peering.ui.kit.PeeringMenu
import pl.dmq.peering.ui.kit.PeeringMenuItem
import pl.dmq.peering.ui.kit.SessionIcons
import pl.dmq.peering.ui.kit.sessionSurface
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.PillShape
import pl.dmq.peering.ui.theme.StatusCardShape

/**
 * The bar across the top of the picture: lock, the status pill, the mosaic's buttons and the terminal. The buttons hide
 * while the pill is open, and the card takes the whole width.
 */
@Composable
fun StatusTopBar(ui: StatusUi, actions: StatusActions, expanded: Boolean, onTap: () -> Unit, modifier: Modifier = Modifier) {
    Row(
        modifier.fillMaxWidth().padding(horizontal = if (expanded) 8.dp else 6.dp),
        horizontalArrangement = Arrangement.spacedBy(5.dp),
    ) {
        AnimatedVisibility(!expanded, enter = Motion.enter, exit = Motion.leave) { LockButton(ui, actions) }
        Box(
            Modifier.weight(1f)
                .sessionSurface(if (expanded) StatusCardShape else PillShape)
                .animateContentSize(Motion.spring()),
        ) {
            if (expanded) StatusCard(ui, actions, onTap) else ClosedPill(ui, onTap, actions.onSearch)
        }
        AnimatedVisibility(!expanded, enter = Motion.enter, exit = Motion.leave) { TrailingButtons(ui, actions) }
    }
}

@Composable
private fun TrailingButtons(ui: StatusUi, actions: StatusActions) {
    Row(horizontalArrangement = Arrangement.spacedBy(5.dp)) {
        CircleGlassButton(SessionIcons.search, stringResource(R.string.session_search), actions.onSearch)
        if (ui.canReturnToMosaic) {
            CircleGlassButton(AppIcons.grid, stringResource(R.string.session_back_to_mosaic), actions.onBackToMosaic, tint = PeeringColors.accent)
        }
        if (ui.mosaicWindows != null) {
            CircleGlassButton(AppIcons.close, stringResource(R.string.session_close_mosaic), actions.onCloseMosaic)
        }
        TerminalButton(ui, actions.onOpenTerminal)
    }
}

@Composable
private fun TerminalButton(ui: StatusUi, onOpen: () -> Unit) {
    val running = ui.runningTerminals
    val label = if (running > 0) {
        stringResource(R.string.session_terminals_running, running)
    } else {
        stringResource(R.string.remote_terminal_description)
    }
    val attention = if (ui.terminalAttention) PeeringColors.caution else null
    Box(Modifier.heightIn(min = ChromeMetrics.circleButton)) {
        CircleGlassButton(SessionIcons.terminal, label, { if (ui.terminalOffered) onOpen() }, tint = attention ?: PeeringColors.ink)
        if (running > 0) Badge(running, attention ?: PeeringColors.accent, Modifier.align(Alignment.TopEnd).offset((-1).dp, 1.dp))
    }
}

@Composable
private fun Badge(count: Int, color: Color, modifier: Modifier = Modifier) {
    Box(modifier.clip(PillShape).background(color).widthIn(min = 15.dp).heightIn(min = 15.dp).padding(horizontal = 4.dp), contentAlignment = Alignment.Center) {
        Text("$count", style = PeeringText.caption2.copy(fontSize = 10.sp, fontWeight = FontWeight.Bold), color = PeeringColors.onInk)
    }
}

/** A tap asks which kind of leaving the computer alone is meant, rather than locking at once. */
@Composable
private fun LockButton(ui: StatusUi, actions: StatusActions) {
    LockMenu(ui, actions) { open ->
        CircleGlassButton(
            icon = if (ui.darkened) SessionIcons.lockedShield else AppIcons.encrypted,
            label = stringResource(R.string.remote_lock_description),
            onClick = open,
            tint = if (ui.darkened) PeeringColors.accent else PeeringColors.ink,
        )
    }
}

/** The lock button as the landscape capsule draws it. */
@Composable
internal fun LockRailButton(ui: StatusUi, actions: StatusActions) {
    LockMenu(ui, actions) { open ->
        RailButton(
            if (ui.darkened) SessionIcons.lockedShield else AppIcons.encrypted,
            stringResource(R.string.remote_chip_lock),
            open,
            selected = ui.darkened,
            description = stringResource(R.string.remote_lock_description),
        )
    }
}

@Composable
private fun LockMenu(ui: StatusUi, actions: StatusActions, button: @Composable (open: () -> Unit) -> Unit) {
    var open by remember { mutableStateOf(false) }
    val pick = { action: () -> Unit ->
        open = false
        action()
    }
    Box {
        button { open = true }
        PeeringMenu(expanded = open, onDismiss = { open = false }) {
            if (ui.screenControls) {
                LockItem(R.string.remote_menu_lock, AppIcons.encrypted) { pick(actions.onLock) }
                LockItem(
                    if (ui.darkened) R.string.remote_menu_restore else R.string.remote_menu_dim,
                    if (ui.darkened) SessionIcons.bright else SessionIcons.dim,
                ) { pick(actions.onToggleDark) }
            }
            if (ui.host.canChange) LockItem(R.string.session_sleep, SessionIcons.sleep, destructive = true) { pick(actions.onSleep) }
        }
    }
}

@Composable
private fun LockItem(title: Int, icon: ImageVector, destructive: Boolean = false, onClick: () -> Unit) {
    PeeringMenuItem(title = stringResource(title), icon = icon, onClick = onClick, destructive = destructive)
}
