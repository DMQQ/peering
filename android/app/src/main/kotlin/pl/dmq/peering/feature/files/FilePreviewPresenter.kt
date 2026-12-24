package pl.dmq.peering.feature.files

import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import pl.dmq.peering.session.files.FileBrowserState
import pl.dmq.peering.session.files.FilePath
import pl.dmq.peering.session.files.FilePreview
import pl.dmq.peering.session.files.FileTransfer
import pl.dmq.peering.wire.RemoteFileKind

/**
 * The file open in the preview. Text waits for every byte, since a partial file cannot be read; an image waits the same
 * way. The download the preview's file belongs to is shown beside it, whichever screen started it.
 *
 * Download asks for a destination first ([destinationRequest]); the screen opens the system picker and reports the
 * document back through [destinationChosen], and only then does the download start. Share does the same through
 * [shareRequest]. Save to Photos runs on [galleryScope], which outlives the screen, so turning the phone mid write
 * neither drops the save nor starts it again.
 */
class FilePreviewPresenter(
    private val port: FileBrowsingPort,
    scope: CoroutineScope,
    private val gallery: GalleryWriter,
    private val galleryScope: CoroutineScope = scope,
) {
    private val pendingPath = MutableStateFlow<String?>(null)
    private val destinationPath = MutableStateFlow<String?>(null)
    private val wrapChoice = MutableStateFlow<Pair<String, Boolean>?>(null)
    private val pendingShare = MutableStateFlow<ShareRequest?>(null)
    private val editor = PreviewEditor(port, scope)
    private val inlineVideo = InlineVideo(port, scope)

    /** The video being fetched or ready to play. */
    val video: StateFlow<VideoState?> = inlineVideo.state

    /** The file whose destination the screen should ask for, or null while no picker is due. */
    val destinationRequest: StateFlow<String?> = pendingPath.asStateFlow()

    /** The file to hand to the share sheet, or null while none is due. */
    val shareRequest: StateFlow<ShareRequest?> = pendingShare.asStateFlow()

    val ui: StateFlow<FilePreviewUi?> = combine(
        port.state,
        port.destinationFailed,
        destinationPath,
        wrapChoice,
        editor.draft,
    ) { browser, failed, path, wrap, draft ->
        derive(browser, failed && path == browser.preview?.path, wrap, draft)
    }.stateIn(scope, SharingStarted.Eagerly, derive(port.state.value, false, null, null))

    fun download() {
        val path = port.state.value.preview?.path ?: return
        pendingPath.value = path
    }

    /** The document the user picked, or null when they backed out of the picker. */
    fun destinationChosen(uri: String?) {
        val path = pendingPath.value ?: return
        pendingPath.value = null
        if (uri == null) return
        destinationPath.value = path
        port.download(path, uri)
    }

    fun toggleWrap() {
        val current = ui.value ?: return
        wrapChoice.value = current.path to !current.wraps
    }

    fun share() {
        val preview = port.state.value.preview ?: return
        if (!isWhole(preview)) return
        pendingShare.value = ShareRequest(FilePath.name(preview.path), preview.contents, MimeTypes.of(preview.path))
    }

    fun shareHandled() = pendingShare.update { null }

    /** The whole file as text for the clipboard, or null when the preview is not a complete text file. */
    fun copyableText(): String? {
        val preview = port.state.value.preview ?: return null
        if (!isWhole(preview) || preview.kind != RemoteFileKind.TEXT) return null
        return TextPreview.text(preview.contents)
    }

    /** A picture the preview already holds whole is written from memory; anything else downloads into the gallery. */
    fun saveToPhotos() {
        val save = gallerySave() ?: return
        galleryScope.launch {
            when (save) {
                is GallerySave.FromPreview -> gallery.report(gallery.write(save.target, save.bytes))
                is GallerySave.Download -> {
                    val uri = gallery.reserve(save.target) ?: return@launch gallery.report(false)
                    destinationPath.value = save.path
                    port.download(save.path, uri)
                }
            }
        }
    }

    private fun gallerySave(): GallerySave? {
        val preview = port.state.value.preview ?: return null
        val target = GalleryTarget.of(preview.path) ?: return null
        val whole = isWhole(preview) && preview.contents.isNotEmpty()
        return if (whole && !target.isVideo) GallerySave.FromPreview(target, preview.contents) else GallerySave.Download(target, preview.path)
    }

    fun cancelDownload() = port.cancelDownload()

    fun close() {
        inlineVideo.stop()
        editor.cancel()
        port.closePreview()
    }

    fun edit() {
        val preview = port.state.value.preview?.takeIf(::isEditable) ?: return
        editor.begin(preview.path, TextPreview.text(preview.contents) ?: return)
    }

    fun type(text: String) = editor.type(text)

    fun cancelEdit() = editor.cancel()

    fun save() = editor.save()

    fun play(path: String) = inlineVideo.play(path)

    /** A preview that stays unanswered is asked for again, twice, since a lost request looks exactly like a slow one. */
    suspend fun keepAsking(path: String) {
        repeat(EXTRA_ATTEMPTS) {
            delay(ANSWER_WAIT_MILLIS)
            val preview = port.state.value.preview
            if (preview?.path != path || !preview.isLoading) return
            port.retryPreview(path)
        }
    }

    private fun isEditable(preview: FilePreview): Boolean =
        isWhole(preview) && preview.kind == RemoteFileKind.TEXT && TextPreview.text(preview.contents) != null

    private fun derive(browser: FileBrowserState, destinationFailed: Boolean, wrap: Pair<String, Boolean>?, draft: TextDraft?): FilePreviewUi? {
        val preview = browser.preview ?: return null
        val content = content(preview)
        return FilePreviewUi(
            path = preview.path,
            content = content,
            download = download(browser.transfer, preview.path, destinationFailed),
            wraps = wrap?.takeIf { it.first == preview.path }?.second ?: wrapsByDefault(preview.path),
            canShare = isWhole(preview),
            canSaveToPhotos = GalleryTarget.of(preview.path) != null,
            canCopy = isWhole(preview) && preview.kind == RemoteFileKind.TEXT && TextPreview.lines(preview.contents) != null,
            canDownload = !preview.isTruncated || preview.kind == RemoteFileKind.VIDEO,
            canEdit = isEditable(preview),
            editing = draft?.takeIf { it.path == preview.path },
            isSaving = browser.save?.isSaving == true,
            hasChanges = draft != null && !draft.text.toByteArray().contentEquals(preview.contents),
            saveFailure = browser.save?.takeIf { it.path == preview.path }?.failure,
            shownBytes = preview.contents.size.toLong().takeIf { preview.isComplete && preview.kind != RemoteFileKind.VIDEO },
            totalBytes = preview.totalBytes,
            modifiedEpochMillis = modified(browser, preview.path),
        )
    }

    private fun modified(browser: FileBrowserState, path: String): Long? {
        val listing = browser.listing?.takeIf { it.path == FilePath.parent(path) } ?: return null
        val entry = listing.entries.firstOrNull { it.name == FilePath.name(path) } ?: return null
        return FileRowUi(entry, FileGlyph.of(entry), isSelected = false).modifiedEpochMillis
    }

    private fun isWhole(preview: FilePreview): Boolean = preview.isComplete && !preview.isTruncated && preview.failure == null

    private fun content(preview: FilePreview): PreviewContent {
        preview.failure?.let { return PreviewContent.Failed(it) }
        if (!preview.isComplete) {
            val total = preview.totalBytes
            return PreviewContent.Loading(total?.takeIf { it > 0 }?.let { preview.contents.size.toDouble() / it })
        }
        // Only the header came: the player fetches the rest.
        if (preview.kind == RemoteFileKind.VIDEO) return PreviewContent.Video(preview.totalBytes ?: 0L)
        return when (preview.kind) {
            RemoteFileKind.TEXT -> textContent(preview)
            RemoteFileKind.IMAGE ->
                if (preview.isTruncated) PreviewContent.TooLarge(preview.totalBytes ?: 0L) else PreviewContent.Image(preview.contents)
            RemoteFileKind.PDF ->
                if (preview.isTruncated) PreviewContent.TooLarge(preview.totalBytes ?: 0L, isDocument = true) else PreviewContent.Pdf(preview.contents)
            else -> PreviewContent.Unsupported(preview.kind)
        }
    }

    private fun textContent(preview: FilePreview): PreviewContent {
        val lines = TextPreview.lines(preview.contents) ?: return PreviewContent.Unsupported(RemoteFileKind.TEXT)
        if (preview.contents.isEmpty()) return PreviewContent.Empty
        val shown = preview.contents.size.toLong()
        val total = preview.totalBytes ?: shown
        val extension = FileGlyph.extensionOf(FilePath.name(preview.path))
        if (extension in MARKDOWN_EXTENSIONS) {
            return PreviewContent.Markdown(MarkdownBlocks.parse(lines.joinToString("\n")), shown, total, preview.isTruncated)
        }
        return PreviewContent.Text(
            lines = lines,
            shownBytes = shown,
            totalBytes = total,
            isTruncated = preview.isTruncated,
            showsLineNumbers = !wrapsByDefault(preview.path),
        )
    }

    /** Prose reads wrapped; code and data read better with the lines as written. */
    private fun wrapsByDefault(path: String): Boolean {
        val glyph = FileGlyph.byName(FilePath.name(path))
        return glyph != FileGlyph.CODE && FileGlyph.extensionOf(FilePath.name(path)) !in DATA_EXTENSIONS
    }

    private fun download(transfer: FileTransfer, path: String, destinationFailed: Boolean): DownloadStatus =
        DownloadStatuses.of(transfer, path)
            ?: if (destinationFailed) DownloadStatus.Failed(DownloadProblem.Destination) else DownloadStatus.Idle

    private companion object {
        val MARKDOWN_EXTENSIONS = setOf("md", "markdown")
        const val EXTRA_ATTEMPTS = 2
        const val ANSWER_WAIT_MILLIS = 8_000L
        val DATA_EXTENSIONS = setOf("json", "csv", "tsv", "log", "xml", "plist", "yaml", "yml", "toml", "ini")
    }
}
