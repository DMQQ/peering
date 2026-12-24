package pl.dmq.peering.session.files

/** A file or folder on this phone, as a folder being sent is walked. */
interface UploadNode {
    val name: String
    val isFolder: Boolean
    val bytes: Long

    /** What the sender reads the bytes from. */
    val source: String

    /** Throws when the folder cannot be opened. */
    fun children(): List<UploadNode>
}

/** One thing to make or send. [isUnreadable] marks a folder that could not be opened. */
data class FolderUploadEntry(
    val path: String,
    val name: String,
    val isFolder: Boolean,
    val bytes: Long,
    val source: String,
    val isUnreadable: Boolean = false,
)

/** Where a folder run stands: files [sent] of [total], the one going now, and the names that did not arrive. */
data class FolderUploadProgress(
    val sent: Int,
    val total: Int,
    val current: String = "",
    val failed: List<String> = emptyList(),
    val isRunning: Boolean = true,
    /** The chosen folder held nothing, so nothing was made. */
    val isEmpty: Boolean = false,
)

object FolderWalk {
    /** [root] and everything inside it, in the order it has to happen: a folder before what it holds, names in order. */
    fun entries(root: UploadNode, destination: String): List<FolderUploadEntry> {
        val path = FilePath.child(destination, root.name)
        val entry = FolderUploadEntry(path, root.name, root.isFolder, root.bytes, root.source)
        if (!root.isFolder) return listOf(entry)
        val children = try {
            root.children()
        } catch (failure: Exception) {
            return listOf(entry.copy(isUnreadable = true))
        }
        return listOf(entry) + children.sortedBy { it.name }.flatMap { entries(it, path) }
    }
}

object FolderUploadRun {
    /**
     * Makes and sends [entries] one at a time. One that fails does not cost the rest. [send] answers whether it arrived;
     * With the link gone, what is left is counted as not sent. [isCancelled] ends the run with nothing more reported.
     */
    suspend fun run(
        entries: List<FolderUploadEntry>,
        isOnline: () -> Boolean,
        send: suspend (FolderUploadEntry) -> Boolean,
        report: (FolderUploadProgress) -> Unit,
        isCancelled: () -> Boolean = { false },
    ) {
        if (entries.size <= 1 && entries.all { it.isFolder }) {
            return report(FolderUploadProgress(0, 0, isRunning = false, isEmpty = true))
        }
        var progress = FolderUploadProgress(sent = 0, total = entries.count { !it.isFolder })
        for ((index, entry) in entries.withIndex()) {
            if (index > 0 && isCancelled()) return
            if (!entry.isFolder) progress = progress.copy(current = entry.name)
            report(progress)
            val arrived = isOnline() && !entry.isUnreadable && entry.bytes <= TransferLimits.MAXIMUM_PHONE_UPLOAD_BYTES && send(entry)
            if (entry.isFolder) continue
            progress = if (arrived) progress.copy(sent = progress.sent + 1) else progress.copy(failed = progress.failed + entry.name)
        }
        if (!isCancelled()) report(progress.copy(isRunning = false))
    }
}
