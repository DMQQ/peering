package pl.dmq.peering.feature.files

import pl.dmq.peering.session.files.FileKind
import pl.dmq.peering.session.files.FilePath
import pl.dmq.peering.session.files.FileUpload
import pl.dmq.peering.session.files.FolderArrangement
import pl.dmq.peering.session.files.FolderUploadProgress
import pl.dmq.peering.session.files.FolderWait
import pl.dmq.peering.wire.RemoteDirectoryEntry
import pl.dmq.peering.wire.RemoteEntryKind

enum class FileListStatus {
    LOADING,
    ERROR,
    OFFLINE,
    EMPTY,
    NO_MATCH,
    FILTERED,
    ALL_HIDDEN,
    CONTENT,
}

/** One row of the folder. [modifiedEpochMillis] is null when the computer sent no date. */
data class FileRowUi(
    val entry: RemoteDirectoryEntry,
    val glyph: FileGlyph,
    val isSelected: Boolean,
) {
    val name: String get() = entry.name
    val isFolder: Boolean get() = entry.isDirectory
    val kind: FileKind get() = FileKind.of(entry.name, entry.isDirectory, entry.isExecutable)
    val modifiedEpochMillis: Long? get() = entry.modified?.let { (it * MILLIS + APPLE_EPOCH_MILLIS).toLong() }

    private companion object {
        const val MILLIS = 1000.0

        /** The wire counts seconds from 2001-01-01. */
        const val APPLE_EPOCH_MILLIS = 978_307_200_000L
    }
}

/** A dialog over the list. */
sealed interface FileDialog {
    enum class Purpose { NEW_FOLDER, NEW_FILE, RENAME }

    enum class NameProblem { INVALID, TAKEN }

    data class Name(
        val purpose: Purpose,
        val text: String,
        val target: RemoteDirectoryEntry? = null,
        val problem: NameProblem? = null,
    ) : FileDialog {
        val kind: RemoteEntryKind get() = if (purpose == Purpose.NEW_FILE) RemoteEntryKind.FILE else RemoteEntryKind.FOLDER
    }

    /** The one guard between a tap and a program running on the computer, so it is asked every time. */
    data class ConfirmRun(val entry: RemoteDirectoryEntry, val path: String) : FileDialog

    data class ConfirmDelete(val entries: List<RemoteDirectoryEntry>, val toTrash: Boolean = true) : FileDialog {
        val includesFolder: Boolean get() = entries.any { it.isDirectory }
    }
}

/** What the file list shows. [isRefreshing] is set while a new folder is being listed over the old one. */
data class FileListUi(
    val status: FileListStatus,
    val path: String?,
    val breadcrumbs: List<FilePath.Breadcrumb>,
    val entries: List<FileRowUi>,
    val failure: String?,
    val failureKind: FileFailureKind,
    /** What to say about a folder that is slow to open, or null to say nothing. */
    val wait: FolderWait?,
    val isTruncated: Boolean,
    val isRefreshing: Boolean,
    val canGoUp: Boolean,
    val arrangement: FolderArrangement,
    val showsHidden: Boolean,
    val query: String,
    val selectedCount: Int,
    val dialog: FileDialog?,
    val changeFailure: String?,
    val isChanging: Boolean,
    val isOffline: Boolean,
    val upload: FileUpload,
    val folderUpload: FolderUploadProgress? = null,
    val download: DownloadStatus,
    /** True while there is a running shell to put a path on or to run a file beside. */
    val canUseShell: Boolean = false,
    /** A browser for everyone: no permission bits, breadcrumbs or `..`, and nothing above [floor]. */
    val isPlain: Boolean = false,
    val floor: String? = null,
    /** Whether the folder holds anything at all, shown or not. */
    val hasEntries: Boolean = false,
    /** How many hidden files match the search while none that shows does. */
    val hiddenMatches: Int = 0,
    /** Whether a delete can be undone from the computer's Trash. */
    val deletesToTrash: Boolean = true,
    val transfer: ActiveTransfer? = null,
) {
    val isSelecting: Boolean get() = selectedCount > 0

    /** New entries, renames and deletes wait for a folder, a live link and the last change's answer. */
    val canChange: Boolean
        get() = path != null && !isOffline && !isChanging && upload !is FileUpload.Running && folderUpload?.isRunning != true
}
