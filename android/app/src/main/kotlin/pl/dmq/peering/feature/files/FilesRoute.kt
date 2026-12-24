package pl.dmq.peering.feature.files

import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import pl.dmq.peering.R
import pl.dmq.peering.feature.remote.HubTab
import pl.dmq.peering.feature.remote.ReportHubPage
import pl.dmq.peering.peeringApplication
import pl.dmq.peering.session.files.FilePath

/**
 * The files of one computer: its folders under a path bar, and the file open in the preview over them. A [hosted] page
 * sits under a switcher that closes it, so the folder bar has no back arrow of its own; a preview keeps its own. With
 * [picksToSave] it only reads: no new files, no sending, no hub report, as the dock's Get file sheet.
 */
@Composable
fun FilesRoute(
    port: FileBrowsingPort,
    onBack: () -> Unit,
    modifier: Modifier = Modifier,
    hosted: Boolean = false,
    picksToSave: Boolean = false,
    plain: PlainBrowsing? = null,
    destinationAction: DestinationAction? = null,
) {
    val scope = rememberCoroutineScope()
    val list = remember(port) { FileListPresenter(port, scope, plain) }
    val context = LocalContext.current
    val preview = remember(port) { FilePreviewPresenter(port, scope, MediaStoreGalleryWriter(context), context.peeringApplication.scope) }
    val peeker = remember(port) { FilePeeker(port, list) }
    val listUi by list.ui.collectAsState()
    val previewUi by preview.ui.collectAsState()
    val online by port.online.collectAsState()

    LaunchedEffect(port) { list.start() }
    LaunchedEffect(online) {
        val open = previewUi
        if (online && open != null && (open.content is PreviewContent.Loading || open.content is PreviewContent.Failed)) port.preview(open.path)
    }
    val loading = previewUi?.takeIf { it.content is PreviewContent.Loading }?.path
    LaunchedEffect(loading, online) { if (loading != null && online) preview.keepAsking(loading) }
    FileLaunchers(list, preview)
    // The Get file panel shares the browser's one preview slot with the Files tab, so leaving it must not leave a file open there.
    if (picksToSave) {
        DisposableEffect(port) {
            onDispose {
                peeker.dismiss()
                preview.close()
            }
        }
    }
    if (!picksToSave) ReportHubPage(HubTab.FILES, atRoot = previewUi == null)

    fun goBack() {
        when {
            previewUi?.editing != null -> preview.cancelEdit()
            previewUi != null -> preview.close()
            !list.back() -> onBack()
        }
    }
    // A hosted page at its root leaves back to the hub's activity, so the system's own back animation can play.
    BackHandler(enabled = !hosted || previewUi != null || listUi.isSelecting || listUi.query.isNotEmpty() || listUi.canGoUp, onBack = ::goBack)

    val uploads = rememberUploadPickers(list)
    // A pushed page of the computer's files has Done, or the destination's action, where the Files tab has none.
    val done = stringResource(R.string.files_done)
    val action = destinationAction ?: DestinationAction(done, isAvailable = true, onBack).takeIf { plain != null && !hosted }
    val page = FilesPage(list, preview, peeker, hosted, picksToSave, ::goBack, uploads, action)

    FilesScaffold(listUi, previewUi.takeIf { peeker.row == null }, page, modifier)
    FilePeekHost(page, listUi, previewUi)
    FileDialogHost(listUi.dialog, list)
}

/** The system pickers a download or a share needs, and what to do with what they return. */
@Composable
private fun FileLaunchers(list: FileListPresenter, preview: FilePreviewPresenter) {
    val context = LocalContext.current
    val chooserTitle = stringResource(R.string.preview_share)
    val listDestination by list.destination.request.collectAsState()
    val previewDestination by preview.destinationRequest.collectAsState()
    val share by preview.shareRequest.collectAsState()
    val saveListed = rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument(OCTET_STREAM)) {
        list.destination.chosen(it?.toString())
    }
    val savePreviewed = rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument(OCTET_STREAM)) {
        preview.destinationChosen(it?.toString())
    }
    LaunchedEffect(listDestination) { listDestination?.let { saveListed.launch(it.suggestedName) } }
    LaunchedEffect(previewDestination) { previewDestination?.let { savePreviewed.launch(FilePath.name(it)) } }
    LaunchedEffect(share) {
        share?.let {
            FileShare.share(context, it, chooserTitle)
            preview.shareHandled()
        }
    }
}

private const val OCTET_STREAM = "application/octet-stream"
