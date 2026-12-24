package pl.dmq.peering.feature.files

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.feature.remote.belowHubSwitcher
import pl.dmq.peering.session.files.FilePath
import pl.dmq.peering.ui.kit.TwoPane
import pl.dmq.peering.ui.kit.rememberWidthClass
import pl.dmq.peering.ui.theme.EmptyState
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText

/** What the panes of the file screens share: the presenters and what a page is allowed to do. */
internal class FilesPage(
    val list: FileListPresenter,
    val preview: FilePreviewPresenter,
    val peeker: FilePeeker,
    val hosted: Boolean,
    val picksToSave: Boolean,
    val onBack: () -> Unit,
    val uploads: UploadPickers,
    /** What a pushed page of the computer's files offers top right; null everywhere else. */
    val action: DestinationAction?,
) {
    /** The computer's Files tab itself, which draws its title in the list and has one button at its foot. */
    fun isFilesTab(ui: FileListUi): Boolean = ui.isPlain && hosted && !picksToSave
}

@Composable
internal fun FilesScaffold(listUi: FileListUi, previewUi: FilePreviewUi?, page: FilesPage, modifier: Modifier) {
    if (rememberWidthClass().twoPane) {
        TwoPane(
            list = { FilesListPane(listUi, page, onBack = { if (!page.list.back()) page.onBack() }, Modifier.fillMaxSize()) },
            detail = previewUi?.let { open -> { PreviewScaffold(open, page.preview, Modifier) } },
            empty = { EmptyState(icon = null, title = stringResource(R.string.files_pane_empty_title), body = stringResource(R.string.files_pane_empty_body), mascot = true) },
            modifier = modifier,
            detailModifier = Modifier.belowHubSwitcher(),
        )
    } else if (previewUi != null) {
        PreviewScaffold(previewUi, page.preview, modifier)
    } else {
        FilesListPane(listUi, page, page.onBack, modifier)
    }
}

/** The open file under its own bar. A picture or PDF runs under the bar, as on the iPhone; text starts below it. */
@Composable
private fun PreviewScaffold(previewUi: FilePreviewUi, preview: FilePreviewPresenter, modifier: Modifier) {
    val underBar = previewUi.content is PreviewContent.Image || previewUi.content is PreviewContent.Pdf
    Scaffold(
        modifier = modifier,
        containerColor = MaterialTheme.colorScheme.background,
        topBar = { PreviewTopBar(previewUi, preview, floating = underBar) },
    ) { padding ->
        FilePreviewScreen(presenter = preview, modifier = if (underBar) Modifier else Modifier.padding(padding))
    }
}

/** The folder list on its own, kept beside an open preview on a wide window, with its controls floating over its foot. */
@Composable
private fun FilesListPane(listUi: FileListUi, page: FilesPage, onBack: () -> Unit, modifier: Modifier) {
    val list = page.list
    val isTab = page.isFilesTab(listUi)
    Scaffold(
        modifier = modifier,
        containerColor = MaterialTheme.colorScheme.background,
        topBar = {
            when {
                listUi.isSelecting -> Box(Modifier.belowHubSwitcher()) { SelectionTopBar(listUi, list) }
                page.action != null -> PlainFolderTopBar(listUi, list, page.action)
                !page.hosted -> FolderTopBar(listUi, onBack = onBack)
            }
        },
    ) { padding ->
        val underSwitcher = if (page.hosted && !listUi.isSelecting) Modifier.belowHubSwitcher() else Modifier
        var barHeightPx by remember { mutableStateOf(0) }
        Box(Modifier.padding(padding).then(underSwitcher)) {
            Column {
                FileBanners(listUi, list)
                FileList(
                    listUi,
                    list,
                    onPeek = { row -> listUi.path?.let { page.peeker.show(row, FilePath.child(it, row.name)) } },
                    modifier = Modifier.weight(1f),
                    bottomInset = if (isTab) DOCK_CLEARANCE else with(LocalDensity.current) { barHeightPx.toDp() },
                    header = if (isTab) ({ FilesTabHeader(listUi, list) }) else null,
                )
            }
            // A server's transfers belong to no live session, so they have no app-wide toast.
            if (!listUi.deletesToTrash) {
                TransferToast(listUi.transfer, { if (it.isDownload) list.cancelDownload() else list.cancelUpload() }, Modifier.align(Alignment.TopCenter))
            }
            if (isTab) {
                FilesAddButton(listUi, list, page.uploads, Modifier.align(Alignment.BottomEnd))
            } else if (listUi.path != null) {
                FilesBottomBar(
                    listUi,
                    list,
                    page.uploads,
                    modifier = Modifier.align(Alignment.BottomCenter).onSizeChanged { barHeightPx = it.height },
                    picksToSave = page.picksToSave,
                )
            }
        }
    }
}

private val DOCK_CLEARANCE = 96.dp
