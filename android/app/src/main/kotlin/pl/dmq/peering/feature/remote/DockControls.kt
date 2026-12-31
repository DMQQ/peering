package pl.dmq.peering.feature.remote

import androidx.compose.foundation.layout.Box
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import pl.dmq.peering.R
import pl.dmq.peering.session.screen.dock.DockButton
import pl.dmq.peering.session.screen.tour.TourTarget
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.SessionIcons
import pl.dmq.peering.ui.kit.tourAnchor
import pl.dmq.peering.wire.Modifiers

/** One button of the dock or a rail, drawn as the phone draws it and wired to the chrome's handlers. */
@Composable
internal fun DockControlButton(
    button: DockButton,
    state: ChromeState,
    handlers: ChromeHandlers,
    modifier: Modifier = Modifier,
    arrowsStand: ArrowPadSide = ArrowPadSide.OVER_DOCK,
) {
    fun panel() = when (button) {
        DockButton.SOURCES -> SessionPanel.SOURCES
        DockButton.TRACKPAD -> SessionPanel.TRACKPAD
        DockButton.CLIPBOARD -> SessionPanel.CLIPBOARD
        DockButton.FILES -> SessionPanel.FILES
        else -> SessionPanel.SHORTCUTS
    }
    @Composable
    fun toggle(icon: androidx.compose.ui.graphics.vector.ImageVector, label: Int, enabled: Boolean = true) = RailButton(
        icon, stringResource(label), { handlers.onPanel(panel()) }, modifier, selected = state.openPanel == panel(), enabled = enabled,
    )
    @Composable
    fun key(icon: androidx.compose.ui.graphics.vector.ImageVector, label: Int, code: Int, modifiers: Long = 0L) =
        RailButton(icon, stringResource(label), { handlers.onKey(code, modifiers) }, modifier)
    when (button) {
        DockButton.SOURCES -> toggle(SessionIcons.apps, R.string.remote_dock_apps)
        DockButton.TRACKPAD -> toggle(AppIcons.trackpad, R.string.dock_trackpad)
        DockButton.CLIPBOARD -> toggle(SessionIcons.clipboard, R.string.remote_dock_clipboard)
        DockButton.FILES -> toggle(AppIcons.folder, R.string.files_get_file, enabled = state.filesAvailable)
        DockButton.SHORTCUTS -> toggle(AppIcons.command, R.string.remote_dock_shortcuts)
        DockButton.KEYS -> RailButton(
            if (state.keyboardShown) SessionIcons.keyboardOn else SessionIcons.keyboard,
            stringResource(R.string.remote_keyboard), handlers.onKeyboard, modifier.tourAnchor(TourTarget.KEYS), selected = state.keyboardShown,
        )
        DockButton.TAB -> key(SessionIcons.tab, R.string.remote_key_tab, TAB)
        DockButton.ENTER -> key(SessionIcons.enter, R.string.dock_return, ENTER_KEY)
        DockButton.ARROWS -> ArrowsRailButton(arrowsStand, modifier) { handlers.onKey(it.keyCode, 0L) }
        DockButton.DELETE -> RailButton(SessionIcons.delete, stringResource(R.string.remote_key_delete), handlers.onDelete, modifier)
        DockButton.ESCAPE -> key(SessionIcons.escape, R.string.remote_key_escape_short, ESCAPE)
        DockButton.MISSION_CONTROL -> key(SessionIcons.missionControl, R.string.remote_dock_mission_control, ArrowKey.UP.keyCode, Modifiers.CONTROL)
    }
}

/** The one button for the four arrows, which stand over the dock or beside the rail it is in. */
@Composable
internal fun ArrowsRailButton(side: ArrowPadSide, modifier: Modifier = Modifier, press: (ArrowKey) -> Unit) {
    var isOpen by remember { mutableStateOf(false) }
    Box(modifier, propagateMinConstraints = true) {
        RailButton(SessionIcons.arrows, stringResource(R.string.remote_arrows), { isOpen = !isOpen }, selected = isOpen)
        ArrowPad(isOpen, side, onClose = { isOpen = false }, press)
    }
}

private const val ENTER_KEY = 36
