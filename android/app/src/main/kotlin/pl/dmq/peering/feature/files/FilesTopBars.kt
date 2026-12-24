package pl.dmq.peering.feature.files

import androidx.compose.material.icons.Icons
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.kit.PeeringMenuItem
import pl.dmq.peering.ui.kit.PeeringMenu
import pl.dmq.peering.session.files.HomeFolder
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.Modifier
import androidx.compose.ui.Alignment
import androidx.compose.runtime.setValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.getValue
import androidx.compose.material3.TextButton
import androidx.compose.material3.CenterAlignedTopAppBar
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.clickable
import androidx.compose.material.icons.outlined.DriveFileRenameOutline
import androidx.compose.material.icons.outlined.PlayArrow
import androidx.compose.material.icons.outlined.SelectAll
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import pl.dmq.peering.R
import pl.dmq.peering.session.files.FilePath
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.SessionIcons
import pl.dmq.peering.ui.theme.PeeringColors

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun barColors() = TopAppBarDefaults.topAppBarColors(
    containerColor = Color.Transparent,
    titleContentColor = PeeringColors.ink,
    navigationIconContentColor = PeeringColors.ink,
    actionIconContentColor = PeeringColors.ink,
)

/** The folder's name and a way up, for a page that is not under the hub's switcher. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun FolderTopBar(ui: FileListUi, onBack: () -> Unit) {
    TopAppBar(
        title = { Text(ui.path?.let(FilePath::name) ?: stringResource(R.string.hub_files), maxLines = 1) },
        navigationIcon = {
            IconButton(onClick = onBack) { Icon(AppIcons.back, contentDescription = stringResource(R.string.files_back)) }
        },
        colors = barColors(),
    )
}

/** The count picked, and what can be done to them: all of them, one by itself (download, rename), or delete. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun SelectionTopBar(ui: FileListUi, presenter: FileListPresenter) {
    TopAppBar(
        title = { Text(stringResource(R.string.files_selected, ui.selectedCount)) },
        navigationIcon = {
            IconButton(onClick = presenter::clearSelection) {
                Icon(AppIcons.close, contentDescription = stringResource(R.string.files_clear_selection))
            }
        },
        actions = {
            IconButton(onClick = presenter::selectAll) {
                Icon(Icons.Outlined.SelectAll, contentDescription = stringResource(R.string.files_select_all))
            }
            if (ui.selectedCount == 1) {
                IconButton(onClick = presenter::downloadSelected) {
                    Icon(AppIcons.download, contentDescription = stringResource(R.string.files_download))
                }
                if (ui.canUseShell) {
                    IconButton(onClick = presenter::putSelectedPathInShell) {
                        Icon(SessionIcons.enter, contentDescription = stringResource(R.string.files_put_path))
                    }
                    if (presenter.selectedEntries().singleOrNull()?.isExecutable == true) {
                        IconButton(onClick = presenter::beginRunSelected) {
                            Icon(Icons.Outlined.PlayArrow, contentDescription = stringResource(R.string.files_run))
                        }
                    }
                }
                IconButton(onClick = { presenter.selectedEntries().singleOrNull()?.let(presenter::beginRename) }, enabled = ui.canChange) {
                    Icon(Icons.Outlined.DriveFileRenameOutline, contentDescription = stringResource(R.string.files_rename))
                }
            }
            IconButton(onClick = presenter::beginDeleteSelected, enabled = ui.canChange) {
                Icon(AppIcons.delete, contentDescription = stringResource(R.string.files_delete))
            }
        },
        colors = TopAppBarDefaults.topAppBarColors(
            containerColor = PeeringColors.containerHigh,
            titleContentColor = PeeringColors.ink,
            navigationIconContentColor = PeeringColors.ink,
            actionIconContentColor = PeeringColors.ink,
        ),
    )
}

/** The one action a destination choosing page offers once a folder is on screen, such as sending shared files there. */
data class DestinationAction(val title: String, val isAvailable: Boolean, val perform: () -> Unit)

/**
 * A pushed folder page of the computer's files: the folder's name over a trail of the folders above, a tap on it to jump
 * to one of them, and Done or the destination's action.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun PlainFolderTopBar(ui: FileListUi, presenter: FileListPresenter, action: DestinationAction) {
    CenterAlignedTopAppBar(
        title = { TitleWithAncestors(ui, presenter) },
        navigationIcon = {
            HomeFolder.parent(ui.path, ui.floor)?.let { parent ->
                IconButton(onClick = { presenter.goTo(parent) }) {
                    Icon(AppIcons.back, contentDescription = stringResource(R.string.files_back_to, folderTitle(parent, ui.floor)))
                }
            }
        },
        actions = {
            TextButton(onClick = action.perform, enabled = action.isAvailable) {
                Text(action.title, color = if (action.isAvailable) PeeringColors.accent else PeeringColors.tertiary)
            }
        },
        colors = barColors(),
    )
}

@Composable
private fun TitleWithAncestors(ui: FileListUi, presenter: FileListPresenter) {
    var open by remember { mutableStateOf(false) }
    val ancestors = HomeFolder.ancestors(ui.path, ui.floor)
    Box {
        Column(
            Modifier.clickable(enabled = ancestors.isNotEmpty()) { open = true },
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Text(folderTitle(ui.path, ui.floor), style = PeeringText.headline, maxLines = 1, overflow = TextOverflow.Ellipsis)
            HomeFolder.trail(ui.path, ui.floor, stringResource(R.string.files_home))?.let {
                Text(it, style = PeeringText.caption2, color = PeeringColors.muted, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
        }
        PeeringMenu(expanded = open, onDismiss = { open = false }) {
            ancestors.forEach { path ->
                PeeringMenuItem(folderTitle(path, ui.floor), { open = false; presenter.goTo(path) }, icon = AppIcons.folder)
            }
        }
    }
}
