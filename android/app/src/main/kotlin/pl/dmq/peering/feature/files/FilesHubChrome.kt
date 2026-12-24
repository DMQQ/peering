package pl.dmq.peering.feature.files

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Add
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.feature.terminal.railPress
import pl.dmq.peering.session.files.HomeFolder
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.PeeringMenu
import pl.dmq.peering.ui.kit.PeeringMenuDivider
import pl.dmq.peering.ui.kit.sessionSurface
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText

/** The folder's name, or "Home" at the floor. */
@Composable
internal fun folderTitle(path: String?, floor: String?): String =
    if (path == null) stringResource(R.string.hub_files) else HomeFolder.title(path, floor, stringResource(R.string.files_home))

/** The first things of the Files tab's list: the folder as a large title with a way up, and the search under it. */
@Composable
internal fun FilesTabHeader(ui: FileListUi, presenter: FileListPresenter) {
    Column(Modifier.padding(start = 16.dp, end = 16.dp, bottom = 8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        LargeTitle(ui, presenter)
        SearchCapsule(ui, presenter, SEARCH_HEIGHT, Modifier.fillMaxWidth())
    }
}

@Composable
private fun LargeTitle(ui: FileListUi, presenter: FileListPresenter) {
    Row(
        Modifier.padding(top = 6.dp, bottom = 2.dp),
        horizontalArrangement = Arrangement.spacedBy(12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        HomeFolder.parent(ui.path, ui.floor)?.let { parent ->
            val label = stringResource(R.string.files_back_to, folderTitle(parent, ui.floor))
            Box(Modifier.size(36.dp).railPress({ presenter.goTo(parent) }).sessionSurface(CircleShape), contentAlignment = Alignment.Center) {
                Icon(AppIcons.back, contentDescription = label, tint = PeeringColors.ink, modifier = Modifier.size(17.dp))
            }
        }
        Text(
            folderTitle(ui.path, ui.floor),
            style = PeeringText.display(size = 34f, tracking = -0.8f),
            color = PeeringColors.ink,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.semantics { heading() },
        )
    }
}

/** The Files tab's one button for making and sending, at the foot where the iPhone's dock has it. */
@Composable
internal fun FilesAddButton(ui: FileListUi, presenter: FileListPresenter, uploads: UploadPickers, modifier: Modifier = Modifier) {
    var open by remember { mutableStateOf(false) }
    val label = stringResource(R.string.files_add)
    Box(modifier.navigationBarsPadding().padding(16.dp)) {
        Box(
            Modifier.size(52.dp).railPress({ open = true }, enabled = ui.canChange).background(PeeringColors.accent, CircleShape),
            contentAlignment = Alignment.Center,
        ) {
            Icon(Icons.Outlined.Add, contentDescription = label, tint = PeeringColors.ink, modifier = Modifier.size(22.dp))
        }
        PeeringMenu(expanded = open, onDismiss = { open = false }) {
            NewItems(presenter) { open = false }
            PeeringMenuDivider()
            UploadItems(uploads) { open = false }
        }
    }
}

private val SEARCH_HEIGHT = 48.dp
