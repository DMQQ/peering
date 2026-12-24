package pl.dmq.peering.ui.wiring

import android.content.Context
import android.net.Uri
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.SharingStarted
import pl.dmq.peering.DebugLog
import pl.dmq.peering.R
import pl.dmq.peering.feature.files.FileShare
import pl.dmq.peering.feature.files.MimeTypes
import pl.dmq.peering.feature.files.ReceivedFilesPort
import pl.dmq.peering.session.controller.SessionController
import pl.dmq.peering.session.files.FileBrowser
import pl.dmq.peering.session.files.FileTransfer
import pl.dmq.peering.wire.FileOffer
import java.io.File
import java.io.IOException

/** The files the computer offered, fetched through the session's file browser into the cache and handed to the share sheet. */
internal class ControllerReceivedFiles(
    private val controller: SessionController,
    private val downloads: SessionDownloads,
    private val context: Context,
    scope: CoroutineScope,
) : ReceivedFilesPort {
    init {
        scope.launch(Dispatchers.IO) { FileShare.pruneReceived(context) }
    }

    override val offers: StateFlow<List<FileOffer>> =
        controller.state.map { it.fileOffers }.stateIn(scope, SharingStarted.Eagerly, controller.state.value.fileOffers)

    override suspend fun fetchAndShare(offer: FileOffer): String? {
        val browser = controller.files ?: return context.getString(R.string.received_unavailable)
        if (!downloads.claimForOffer { browser.state.value.transfer is FileTransfer.Running }) return context.getString(R.string.received_busy)
        try {
            return fetch(browser, offer)
        } finally {
            downloads.releaseOffer()
        }
    }

    private suspend fun fetch(browser: FileBrowser, offer: FileOffer): String? {
        val name = if (offer.isFolder) "${offer.name}.zip" else offer.name
        val target = try {
            withContext(Dispatchers.IO) {
                val file = FileShare.receivedFile(context, offer.id, name)
                downloads.begin(SafDownloadSink.open(context.contentResolver, Uri.fromFile(file)))
                file
            }
        } catch (failure: IOException) {
            return context.getString(R.string.received_destination_failed)
        }
        val before = browser.state.value.transfer
        if (offer.isFolder) browser.downloadFolder(offer.path) else browser.download(offer.path)
        try {
            val ended = browser.state.map { it.transfer }.first { OfferTransfer.ends(it, before, offer.path) }
            if (ended is FileTransfer.Finished) downloads.commitAndAwait(ended.expectedMd5) else downloads.settled()
            if (ended !is FileTransfer.Finished || downloads.destinationFailed.value || downloads.corrupt.value) {
                downloads.discard()
                return discard(target)
            }
            // The card says what became of it, so the Files list does not also call it saved.
            browser.cancelDownload()
        } catch (cancelled: CancellationException) {
            discard(target)
            throw cancelled
        }
        val shared = FileShare.shareCached(context, target, MimeTypes.of(name), context.getString(R.string.received_share_title))
        return if (shared) null else context.getString(R.string.received_no_app)
    }

    override fun cancelFetch() {
        controller.files?.cancelDownload()
        downloads.discard()
    }

    override fun dismiss(id: String) {
        controller.dismissFileOffer(id)
        FileShare.forgetReceived(context, id)
    }

    private fun discard(file: File): String {
        if (!file.delete()) DebugLog.w(TAG, { "could not remove the unfinished file" }, null)
        return ""
    }

    private companion object {
        const val TAG = "ReceivedFiles"
    }
}
