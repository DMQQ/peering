package pl.dmq.peering.feature.files

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.height
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.FileUpload
import androidx.compose.material.icons.outlined.OpenInNew
import androidx.compose.material.icons.outlined.PhotoLibrary
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import pl.dmq.peering.R
import pl.dmq.peering.session.files.FilePath
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.CardShape
import pl.dmq.peering.ui.kit.cardBackground
import pl.dmq.peering.ui.kit.SessionIcons
import pl.dmq.peering.ui.kit.tappable
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText

/** What the menu under a peek can do with the file. A null action is not offered; each one ends the peek itself. */
class PeekActions(
    val open: () -> Unit,
    val download: () -> Unit,
    /** Both set for a folder that files can be sent into. */
    val uploadHere: (() -> Unit)?,
    val uploadPhotosHere: (() -> Unit)?,
    val putPath: (() -> Unit)?,
    val select: (() -> Unit)?,
    val rename: (() -> Unit)?,
    val delete: (() -> Unit)?,
)

/**
 * The file in a long press: the picture, the PDF or the first lines above, or a card of what the row already knows,
 * and a menu under it. [preview] is the browser's open file, which this shows only while it is this one.
 */
@Composable
internal fun FilePeekDialog(
    row: FileRowUi,
    path: String,
    preview: FilePreviewUi?,
    plain: Boolean,
    actions: PeekActions,
    onDismiss: () -> Unit,
) {
    Dialog(onDismissRequest = onDismiss, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        Column(Modifier.widthIn(max = PEEK_WIDTH).padding(24.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            // A folder shows its menu alone.
            if (!row.isFolder) PeekContents(row, path, preview, plain)
            PeekMenu(actions, row.isFolder)
        }
    }
}

@Composable
private fun PeekContents(row: FileRowUi, path: String, preview: FilePreviewUi?, plain: Boolean) {
    Box(Modifier.fillMaxWidth().height(PEEK_HEIGHT).cardBackground().clip(CardShape)) {
        val shown = preview?.takeIf { it.path == path && FilePeek.of(row.entry) == FilePeek.CONTENTS }
        when (val content = shown?.content) {
            is PreviewContent.Text -> Text(
                PeekText.of(content.lines),
                style = PeeringText.caption2Monospaced,
                color = PeeringColors.ink,
                overflow = TextOverflow.Clip,
                modifier = Modifier.fillMaxSize().padding(14.dp),
            )
            is PreviewContent.Markdown, is PreviewContent.Image, is PreviewContent.Pdf, is PreviewContent.Loading ->
                PreviewBody(shown, Modifier.fillMaxSize())
            else -> PeekCard(row, plain)
        }
    }
}

@Composable
private fun PeekCard(row: FileRowUi, plain: Boolean) {
    val detail = rowDetail(row, plain)
    Column(
        Modifier.fillMaxSize().padding(24.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(12.dp, Alignment.CenterVertically),
    ) {
        Icon(row.kind.icon, contentDescription = null, tint = row.kind.tint, modifier = Modifier.size(44.dp))
        Text(row.name, style = PeeringText.headline, color = PeeringColors.ink, textAlign = TextAlign.Center, maxLines = 3, overflow = TextOverflow.Ellipsis)
        Text((detail.mode + detail.rest).trim(), style = PeeringText.subheadline, color = PeeringColors.muted, textAlign = TextAlign.Center)
    }
}

@Composable
private fun PeekMenu(actions: PeekActions, isFolder: Boolean) {
    Column(Modifier.fillMaxWidth().cardBackground().clip(CardShape)) {
        MenuRow(Icons.Outlined.OpenInNew, stringResource(R.string.files_peek_open), actions.open)
        MenuRow(AppIcons.download, stringResource(if (isFolder) R.string.files_download_zip else R.string.files_download), actions.download)
        actions.uploadHere?.let { MenuRow(Icons.Outlined.FileUpload, stringResource(R.string.files_upload_here), it) }
        actions.uploadPhotosHere?.let { MenuRow(Icons.Outlined.PhotoLibrary, stringResource(R.string.files_upload_photos_here), it) }
        actions.rename?.let { MenuRow(AppIcons.edit, stringResource(R.string.files_rename), it) }
        actions.delete?.let { MenuRow(AppIcons.delete, stringResource(R.string.files_delete), it, PeeringColors.danger) }
        actions.putPath?.let { MenuRow(SessionIcons.enter, stringResource(R.string.files_put_path), it) }
        actions.select?.let { MenuRow(AppIcons.check, stringResource(R.string.files_peek_select), it) }
    }
}

@Composable
private fun MenuRow(icon: ImageVector, title: String, onClick: () -> Unit, tint: Color = PeeringColors.ink) {
    Row(
        Modifier.fillMaxWidth().heightIn(min = 48.dp).tappable(onClick).padding(horizontal = 16.dp),
        horizontalArrangement = Arrangement.spacedBy(12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(icon, contentDescription = null, tint = tint, modifier = Modifier.size(20.dp))
        Text(title, style = PeeringText.body, color = tint)
    }
}


private val PEEK_WIDTH = 388.dp
private val PEEK_HEIGHT = 420.dp

/** Shows the peek of whichever row the long press chose, with the menu's actions wired to the list and the preview. */
@Composable
internal fun FilePeekHost(page: FilesPage, listUi: FileListUi, preview: FilePreviewUi?) {
    val row = page.peeker.row ?: return
    val folder = listUi.path ?: return
    val path = FilePath.child(folder, row.name)
    val peeker = page.peeker
    val list = page.list
    val canEdit = !page.picksToSave && listUi.canChange
    val takesFiles = row.isFolder && listUi.canChange
    val actions = PeekActions(
        open = { peeker.open(path) },
        download = { peeker.dismiss(); list.download(row) },
        uploadHere = if (takesFiles) ({ peeker.dismiss(); page.uploads.files(path) }) else null,
        uploadPhotosHere = if (takesFiles) ({ peeker.dismiss(); page.uploads.photos(path) }) else null,
        putPath = if (listUi.canUseShell && !listUi.isPlain) ({ peeker.dismiss(); list.putPathInShell(row.entry) }) else null,
        select = if (page.picksToSave) null else ({ peeker.dismiss(); list.toggleSelected(row) }),
        rename = if (canEdit) ({ peeker.dismiss(); list.beginRename(row.entry) }) else null,
        delete = if (canEdit) ({ peeker.dismiss(); list.beginDelete(listOf(row.entry)) }) else null,
    )
    FilePeekDialog(row, path, preview, listUi.isPlain, actions, onDismiss = peeker::dismiss)
}
