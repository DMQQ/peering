package pl.dmq.peering.feature.files

import pl.dmq.peering.session.files.FileBrowserState
import pl.dmq.peering.session.files.FileNameMatch
import pl.dmq.peering.session.files.FilePath
import pl.dmq.peering.session.files.FolderArrangement
import pl.dmq.peering.session.files.FolderWait
import pl.dmq.peering.session.files.HomeFolder
import pl.dmq.peering.wire.RemoteDirectoryEntry
import java.time.Instant
import java.time.ZoneId

/** What the person has chosen about how the folder is shown. */
internal data class ListView(
    val arrangement: FolderArrangement = FolderArrangement(),
    val showsHidden: Boolean = false,
    val query: String = "",
    val dialog: FileDialog? = null,
    val selectionVersion: Int = 0,
)

/** Folds the browser and the person's choices into what the list shows. */
internal class FileListDerivation(
    private val isPlain: Boolean,
    private val now: Instant,
    private val zone: ZoneId,
    private val deletesToTrash: Boolean,
) {
    fun derive(browser: FileBrowserState, online: Boolean, view: ListView, chosen: Set<String>, shellReady: Boolean): FileListUi {
        val listing = browser.listing
        val all = listing?.entries.orEmpty()
        val matching = all.filter { FileNameMatch.matches(it.name, view.query) }
        val rows = arranged(matching.filter { view.showsHidden || !it.isHidden }, view.arrangement)
            .map { FileRowUi(it, FileGlyph.of(it), it.name in chosen) }
        val failure = browser.browseFailure
        val floor = if (isPlain) HomeFolder.userHome(listing?.path) else null
        return FileListUi(
            status = status(browser, online, view, rows.isEmpty()),
            path = listing?.path,
            breadcrumbs = listing?.path?.takeUnless { isPlain }?.let(FilePath::breadcrumbs).orEmpty(),
            entries = rows,
            failure = failure,
            failureKind = when {
                browser.isListingUnanswered -> FileFailureKind.UNANSWERED
                else -> failure?.let(FileFailureKind::of) ?: FileFailureKind.OTHER
            },
            // A server never asks its owner anything.
            wait = if (deletesToTrash) FolderWait.of(browser.askedPath, browser.foldersRead) else null,
            isTruncated = listing?.isTruncated == true,
            isRefreshing = browser.listingLoading && listing != null,
            canGoUp = HomeFolder.parent(listing?.path, floor) != null,
            arrangement = view.arrangement,
            showsHidden = view.showsHidden,
            query = view.query,
            selectedCount = rows.count { it.isSelected },
            dialog = view.dialog,
            changeFailure = browser.changes.failure,
            isChanging = browser.changes.isRunning,
            isOffline = !online,
            upload = browser.upload,
            folderUpload = browser.folderUpload,
            download = DownloadStatuses.of(browser.transfer, null) ?: DownloadStatus.Idle,
            canUseShell = shellReady,
            isPlain = isPlain,
            floor = floor,
            hasEntries = all.isNotEmpty(),
            hiddenMatches = if (view.showsHidden || rows.isNotEmpty()) 0 else matching.count { it.isHidden },
            deletesToTrash = deletesToTrash,
            transfer = ActiveTransfer.of(browser),
        )
    }

    private fun arranged(entries: List<RemoteDirectoryEntry>, arrangement: FolderArrangement): List<RemoteDirectoryEntry> =
        arrangement.apply(entries, now.epochSecond - FolderArrangement.APPLE_EPOCH_SECONDS.toDouble(), zone)

    private fun status(browser: FileBrowserState, online: Boolean, view: ListView, noRows: Boolean): FileListStatus {
        val listing = browser.listing
        return when {
            browser.browseFailure != null -> FileListStatus.ERROR
            listing == null && !online -> FileListStatus.OFFLINE
            listing == null -> FileListStatus.LOADING
            !noRows -> FileListStatus.CONTENT
            // A filter that matched nothing is an answer about the folder, not a wait.
            view.query.isNotBlank() && listing.entries.isNotEmpty() -> FileListStatus.NO_MATCH
            browser.listingLoading -> FileListStatus.LOADING
            listing.entries.isEmpty() -> FileListStatus.EMPTY
            view.arrangement.isNarrowing -> FileListStatus.FILTERED
            else -> FileListStatus.ALL_HIDDEN
        }
    }

    private val RemoteDirectoryEntry.isHidden: Boolean get() = name.startsWith('.')
}
