package pl.dmq.peering.feature.files

import pl.dmq.peering.session.files.FileBrowserState
import pl.dmq.peering.session.files.FilePath
import pl.dmq.peering.session.files.FileTransfer
import pl.dmq.peering.session.files.FileUpload
import pl.dmq.peering.session.files.FolderUploadProgress

/** A file or folder moving between this phone and the computer, as the toast shows it. */
sealed interface ActiveTransfer {
    /** [percent] is null until the size is known. */
    data class Download(val name: String, val percent: Int?) : ActiveTransfer

    data class Zipping(val name: String) : ActiveTransfer

    data class Upload(val name: String) : ActiveTransfer

    data class Folder(val progress: FolderUploadProgress) : ActiveTransfer

    val isDownload: Boolean get() = this is Download || this is Zipping

    companion object {
        private const val PERCENT = 100
        private const val NAME_LIMIT = 28

        /** The transfer to show, a download before an upload, or null when nothing is moving. */
        fun of(state: FileBrowserState): ActiveTransfer? {
            val running = state.transfer as? FileTransfer.Running
            if (running != null) {
                val plan = running.plan
                val name = FilePath.name(plan.sourcePath)
                if (plan.isZipping) return Zipping(shortened(name))
                val percent = plan.progress?.let { (it * PERCENT).toInt().coerceIn(0, PERCENT) }
                return Download(shortened(if (plan.isFolder) "$name.zip" else name), percent)
            }
            state.folderUpload?.takeIf { it.isRunning }?.let { return Folder(it) }
            val upload = state.upload as? FileUpload.Running ?: return null
            return Upload(shortened(FilePath.name(upload.path)))
        }

        /** Cut in the middle: the count in front of the name and the end of the name both matter. */
        fun shortened(name: String): String =
            if (name.length <= NAME_LIMIT) name else name.take(NAME_LIMIT / 2) + "…" + name.takeLast(NAME_LIMIT / 2 - 1)
    }
}
