package pl.dmq.peering.ui.wiring

import pl.dmq.peering.session.files.FileTransfer

internal object OfferTransfer {
    /**
     * Whether [transfer] is the end of the fetch of [path] begun when the browser showed [before], and not another
     * download's. Idle once the fetch has begun means it was cancelled from the toast.
     */
    fun ends(transfer: FileTransfer, before: FileTransfer, path: String): Boolean = when (transfer) {
        FileTransfer.Idle -> true
        is FileTransfer.Finished -> transfer !== before && transfer.sourcePath == path
        is FileTransfer.Failed -> transfer !== before && transfer.sourcePath == path
        is FileTransfer.Running -> false
    }
}
