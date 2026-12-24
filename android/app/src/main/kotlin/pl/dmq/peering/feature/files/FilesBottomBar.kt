package pl.dmq.peering.feature.files

import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Add
import androidx.compose.material.icons.outlined.CreateNewFolder
import androidx.compose.material.icons.outlined.FileUpload
import androidx.compose.material.icons.outlined.NoteAdd
import androidx.compose.material.icons.outlined.VisibilityOff
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import pl.dmq.peering.R
import pl.dmq.peering.feature.terminal.railPress
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.PeeringMenu
import pl.dmq.peering.ui.kit.PeeringMenuItem
import pl.dmq.peering.ui.kit.SessionIcons
import pl.dmq.peering.ui.kit.sessionSurface
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PillShape
import pl.dmq.peering.wire.RemoteEntryKind

private val BAR_HEIGHT = 48.dp

private val COMPACT_BAR_HEIGHT = 42.dp

/** Under this the full size round buttons leave the search field too little room to type in, so the whole row shrinks. */
private val NARROW_BAR = 400.dp

/**
 * The one bottom row of the folder browser, as on the iPhone: where a shell's browser is above it, then new, a search
 * field with the hidden-files switch inside it, and send. A picker that only saves files to the phone has no new.
 */
@Composable
internal fun FilesBottomBar(
    ui: FileListUi,
    presenter: FileListPresenter,
    uploads: UploadPickers,
    modifier: Modifier = Modifier,
    picksToSave: Boolean = false,
) {
    Column(
        modifier.fillMaxWidth().imePadding().navigationBarsPadding().padding(start = 16.dp, end = 16.dp, top = 8.dp, bottom = 6.dp),
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        ui.path?.takeUnless { ui.isPlain }?.let { LocationLine(it) }
        BoxWithConstraints {
            val height = if (maxWidth < NARROW_BAR) COMPACT_BAR_HEIGHT else BAR_HEIGHT
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                if (!picksToSave) NewButton(ui.canChange, presenter, height)
                SearchCapsule(ui, presenter, height, Modifier.weight(1f))
                SendButton(ui.canChange, uploads, height)
            }
        }
    }
}

@Composable
private fun LocationLine(path: String) {
    Row(
        Modifier.padding(horizontal = 4.dp),
        horizontalArrangement = Arrangement.spacedBy(6.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(AppIcons.folder, contentDescription = null, tint = PeeringColors.muted, modifier = Modifier.size(12.dp))
        Text(
            headTruncated(path),
            color = PeeringColors.muted,
            fontSize = 12.sp,
            fontFamily = FontFamily.Monospace,
            maxLines = 1,
            overflow = TextOverflow.Clip,
        )
    }
}

@Composable
private fun CircleButton(icon: ImageVector, description: String, enabled: Boolean, size: Dp, onClick: () -> Unit) {
    Box(
        Modifier.size(size).railPress(onClick, enabled = enabled).sessionSurface(CircleShape),
        contentAlignment = Alignment.Center,
    ) {
        Icon(icon, contentDescription = description, tint = PeeringColors.ink, modifier = Modifier.size(18.dp))
    }
}

@Composable
private fun NewButton(enabled: Boolean, presenter: FileListPresenter, size: Dp) {
    var open by remember { mutableStateOf(false) }
    Box {
        CircleButton(Icons.Outlined.Add, stringResource(R.string.files_new), enabled, size) { open = true }
        PeeringMenu(expanded = open, onDismiss = { open = false }) {
            NewItems(presenter) { open = false }
        }
    }
}

@Composable
internal fun NewItems(presenter: FileListPresenter, close: () -> Unit) {
    PeeringMenuItem(
        title = stringResource(R.string.files_new_folder),
        icon = Icons.Outlined.CreateNewFolder,
        onClick = {
            close()
            presenter.beginCreate(RemoteEntryKind.FOLDER)
        },
    )
    PeeringMenuItem(
        title = stringResource(R.string.files_new_file),
        icon = Icons.Outlined.NoteAdd,
        onClick = {
            close()
            presenter.beginCreate(RemoteEntryKind.FILE)
        },
    )
}

@Composable
private fun SendButton(enabled: Boolean, uploads: UploadPickers, size: Dp) {
    var open by remember { mutableStateOf(false) }
    Box {
        CircleButton(Icons.Outlined.FileUpload, stringResource(R.string.files_upload), enabled, size) { open = true }
        PeeringMenu(expanded = open, onDismiss = { open = false }) { UploadItems(uploads) { open = false } }
    }
}

@Composable
internal fun SearchCapsule(ui: FileListUi, presenter: FileListPresenter, height: Dp, modifier: Modifier) {
    Row(
        modifier.height(height).sessionSurface(PillShape).padding(start = 14.dp, end = 6.dp),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(SessionIcons.search, contentDescription = null, tint = PeeringColors.muted, modifier = Modifier.size(16.dp))
        Box(Modifier.weight(1f)) {
            if (ui.query.isEmpty()) {
                Text(stringResource(R.string.files_search), color = PeeringColors.tertiary, fontSize = 16.sp, maxLines = 1)
            }
            BasicTextField(
                value = ui.query,
                onValueChange = presenter::setQuery,
                singleLine = true,
                textStyle = TextStyle(color = PeeringColors.ink, fontSize = 16.sp),
                cursorBrush = SolidColor(PeeringColors.accent),
                keyboardOptions = KeyboardOptions(imeAction = ImeAction.Done),
                modifier = Modifier.fillMaxWidth(),
            )
        }
        if (ui.query.isNotEmpty()) {
            Icon(
                SessionIcons.clearSearch,
                contentDescription = stringResource(R.string.files_clear_query),
                tint = PeeringColors.tertiary,
                modifier = Modifier.size(20.dp).railPress({ presenter.setQuery("") }, scale = 0.9f),
            )
        }
        HiddenSwitch(ui, presenter, height)
    }
}

@Composable
private fun HiddenSwitch(ui: FileListUi, presenter: FileListPresenter, barHeight: Dp) {
    Box(
        Modifier.width(36.dp).height(barHeight - 12.dp).toggleable(ui.showsHidden, role = Role.Switch) { presenter.toggleHidden() },
        contentAlignment = Alignment.Center,
    ) {
        Icon(
            if (ui.showsHidden) AppIcons.observe else Icons.Outlined.VisibilityOff,
            contentDescription = stringResource(R.string.files_show_hidden),
            tint = if (ui.showsHidden) PeeringColors.accent else PeeringColors.muted,
            modifier = Modifier.size(18.dp),
        )
    }
}
