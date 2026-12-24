package pl.dmq.peering.feature.settings.dock

import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Bolt
import androidx.compose.ui.graphics.vector.ImageVector
import pl.dmq.peering.R
import pl.dmq.peering.session.screen.dock.DockButton
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.SessionIcons

internal val DockButton.titleRes: Int
    get() = when (this) {
        DockButton.SOURCES -> R.string.dock_editor_apps
        DockButton.KEYS -> R.string.dock_editor_keyboard
        DockButton.TRACKPAD -> R.string.dock_editor_trackpad
        DockButton.CLIPBOARD -> R.string.dock_editor_clipboard
        DockButton.FILES -> R.string.dock_editor_files
        DockButton.SHORTCUTS -> R.string.dock_editor_shortcuts
        DockButton.ESCAPE -> R.string.remote_key_escape_short
        DockButton.TAB -> R.string.dock_editor_tab
        DockButton.ENTER -> R.string.dock_editor_return
        DockButton.DELETE -> R.string.dock_editor_delete
        DockButton.MISSION_CONTROL -> R.string.dock_editor_mission_control
        DockButton.LEFT -> R.string.dock_editor_left
        DockButton.UP -> R.string.dock_editor_up
        DockButton.DOWN -> R.string.dock_editor_down
        DockButton.RIGHT -> R.string.dock_editor_right
    }

internal val DockButton.icon: ImageVector
    get() = when (this) {
        DockButton.SOURCES -> SessionIcons.apps
        DockButton.KEYS -> SessionIcons.keyboard
        DockButton.TRACKPAD -> AppIcons.trackpad
        DockButton.CLIPBOARD -> SessionIcons.clipboard
        DockButton.FILES -> AppIcons.folder
        DockButton.SHORTCUTS -> Icons.Outlined.Bolt
        DockButton.ESCAPE -> SessionIcons.escape
        DockButton.TAB -> SessionIcons.tab
        DockButton.ENTER -> SessionIcons.enter
        DockButton.DELETE -> SessionIcons.delete
        DockButton.MISSION_CONTROL -> SessionIcons.missionControl
        DockButton.LEFT -> SessionIcons.left
        DockButton.UP -> SessionIcons.up
        DockButton.DOWN -> SessionIcons.down
        DockButton.RIGHT -> SessionIcons.right
    }
