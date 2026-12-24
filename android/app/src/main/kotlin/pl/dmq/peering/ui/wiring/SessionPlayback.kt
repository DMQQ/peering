package pl.dmq.peering.ui.wiring

import android.content.ContentResolver
import android.net.Uri
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.withContext
import pl.dmq.peering.DebugLog
import pl.dmq.peering.feature.files.ReceivedFiles
import pl.dmq.peering.session.files.FileBrowser
import pl.dmq.peering.session.files.FilePath
import pl.dmq.peering.session.files.FileTransfer
import pl.dmq.peering.session.files.reportDownloaded
import java.io.File
import java.io.IOException

/** Videos fetched to [folder] to be played. A later download of one is a copy of what is already here. */
internal class SessionPlayback(
    private val browser: FileBrowser,
    private val downloads: SessionDownloads,
    private val resolver: ContentResolver,
    private val folder: File,
) {
    private val fetched = mutableMapOf<String, File>()
    private var fetching: String? = null

    suspend fun fetch(path: String): String? {
        fetched[path]?.takeIf { it.isFile }?.let { return Uri.fromFile(it).toString() }
        val target = File(folder, ReceivedFiles.safeName(FilePath.name(path)))
        val before = browser.state.value.transfer
        val started = withContext(Dispatchers.IO) {
            // One video is kept at a time, so a long look through a folder cannot fill the phone.
            folder.deleteRecursively()
            fetched.clear()
            folder.mkdirs() && downloads.startIfFree({ browser.state.value.transfer is FileTransfer.Running }) { begin(path, target) }
        }
        if (!started || fetching != path) return null
        val ended = browser.state.map { it.transfer }.first { OfferTransfer.ends(it, before, path) }
        if (ended is FileTransfer.Finished) downloads.commitAndAwait(ended.expectedMd5) else downloads.settled()
        fetching = null
        if (ended !is FileTransfer.Finished || downloads.destinationFailed.value || downloads.corrupt.value) return null
        // Not a download the person asked for, so no banner says it was saved.
        browser.cancelDownload()
        fetched[path] = target
        return Uri.fromFile(target).toString()
    }

    private fun begin(path: String, target: File) {
        try {
            downloads.begin(SafDownloadSink.open(resolver, Uri.fromFile(target)))
        } catch (failure: IOException) {
            return DebugLog.w(TAG, { "opening the video's copy failed" }, failure)
        }
        fetching = path
        browser.download(path)
    }

    fun cancel(path: String) {
        if (fetching != path) return
        fetching = null
        browser.cancelDownload()
        downloads.discard()
    }

    /** True when [path] was already here and is now copied into [destination]. */
    fun copy(path: String, destination: Uri): Boolean {
        val file = fetched[path]?.takeIf { it.isFile } ?: return false
        return try {
            resolver.openOutputStream(destination, "w")?.use { output -> file.inputStream().use { it.copyTo(output) } } ?: return false
            browser.reportDownloaded(path)
            true
        } catch (failure: IOException) {
            DebugLog.w(TAG, { "copying the fetched video failed" }, failure)
            false
        }
    }

    private companion object {
        const val TAG = "PeeringPlayback"
    }
}
