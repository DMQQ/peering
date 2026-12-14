package pl.dmq.peering.ui.wiring

import pl.dmq.peering.session.files.FileTransfer

internal object OfferTransfer {
    /** Whether [transfer] is the end of the fetch of [path] begun when the browser showed [before], and not another download's. */
    fun ends(transfer: FileTransfer, before: FileTransfer, path: String): Boolean = transfer !== before && when (transfer) {
        is FileTransfer.Finished -> transfer.sourcePath == path
        is FileTransfer.Failed -> transfer.sourcePath == path
        else -> false
    }
}
