package pl.dmq.peering.feature.remote.search

import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.Redo
import androidx.compose.material.icons.automirrored.outlined.Undo
import androidx.compose.material.icons.outlined.AddBox
import androidx.compose.material.icons.outlined.CameraAlt
import androidx.compose.material.icons.outlined.ContentCut
import androidx.compose.material.icons.outlined.DisabledByDefault
import androidx.compose.material.icons.outlined.Layers
import androidx.compose.material.icons.outlined.LibraryAdd
import androidx.compose.material.icons.outlined.PowerSettingsNew
import androidx.compose.material.icons.outlined.Refresh
import androidx.compose.material.icons.outlined.Restore
import androidx.compose.material.icons.outlined.Save
import androidx.compose.material.icons.outlined.SelectAll
import androidx.compose.ui.graphics.vector.ImageVector
import pl.dmq.peering.session.screen.search.SearchSymbol
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.SessionIcons

internal fun SearchSymbol.icon(): ImageVector = when (this) {
    SearchSymbol.APP -> SessionIcons.apps
    SearchSymbol.WINDOW -> AppIcons.window
    SearchSymbol.DISPLAY -> AppIcons.display
    SearchSymbol.DESKTOP -> Icons.Outlined.Layers
    SearchSymbol.CHAT -> AppIcons.sparkles
    SearchSymbol.TERMINAL -> SessionIcons.terminal
    SearchSymbol.FOLDER -> AppIcons.folder
    SearchSymbol.FILE -> AppIcons.file
    SearchSymbol.COPY -> AppIcons.copy
    SearchSymbol.PASTE -> SessionIcons.clipboard
    SearchSymbol.CUT -> Icons.Outlined.ContentCut
    SearchSymbol.UNDO -> Icons.AutoMirrored.Outlined.Undo
    SearchSymbol.REDO -> Icons.AutoMirrored.Outlined.Redo
    SearchSymbol.SELECT_ALL -> Icons.Outlined.SelectAll
    SearchSymbol.SAVE -> Icons.Outlined.Save
    SearchSymbol.FIND, SearchSymbol.SEARCH, SearchSymbol.SPOTLIGHT -> SessionIcons.search
    SearchSymbol.NEW_TAB -> Icons.Outlined.LibraryAdd
    SearchSymbol.REOPEN_TAB -> Icons.Outlined.Restore
    SearchSymbol.CLOSE -> Icons.Outlined.DisabledByDefault
    SearchSymbol.NEW_WINDOW -> Icons.Outlined.AddBox
    SearchSymbol.RELOAD -> Icons.Outlined.Refresh
    SearchSymbol.QUIT -> Icons.Outlined.PowerSettingsNew
    SearchSymbol.MISSION_CONTROL -> AppIcons.grid
    SearchSymbol.SCREENSHOT -> Icons.Outlined.CameraAlt
    SearchSymbol.LOCK -> AppIcons.encrypted
}
