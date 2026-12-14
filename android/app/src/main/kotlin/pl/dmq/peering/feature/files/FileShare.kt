package pl.dmq.peering.feature.files

import android.content.Context
import android.content.Intent
import androidx.core.content.FileProvider
import java.io.File
import java.io.IOException
import pl.dmq.peering.imaging.SharedFiles

/** Hands a previewed file to the system's share sheet through a copy in the cache that only the receiver may read. */
object FileShare {
    /** False when the copy could not be written. */
    fun share(context: Context, request: ShareRequest, chooserTitle: String): Boolean {
        val directory = File(context.cacheDir, SHARED_DIRECTORY)
        val copy = try {
            SharedFiles.write(directory, request.bytes, extensionOf(request.name))
        } catch (failure: IOException) {
            return false
        }
        val uri = FileProvider.getUriForFile(context, "${context.packageName}.shared", copy)
        val send = Intent(Intent.ACTION_SEND)
            .setType(request.mimeType)
            .putExtra(Intent.EXTRA_STREAM, uri)
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        context.startActivity(Intent.createChooser(send, chooserTitle).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        return true
    }

    /** Hands a file already in the cache's shared folder to the share sheet. False when no app can take it. */
    fun shareCached(context: Context, file: File, mimeType: String, chooserTitle: String): Boolean {
        val uri = FileProvider.getUriForFile(context, "${context.packageName}.shared", file)
        val send = Intent(Intent.ACTION_SEND)
            .setType(mimeType)
            .putExtra(Intent.EXTRA_STREAM, uri)
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        return try {
            context.startActivity(Intent.createChooser(send, chooserTitle).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            true
        } catch (none: android.content.ActivityNotFoundException) {
            false
        }
    }

    /**
     * Where a received file is written before it is shared: its own folder per offer, under the cache the provider serves.
     * Blocks on the disk, so call it off the main thread. Throws [IOException] when the folder cannot be made.
     */
    fun receivedFile(context: Context, offerId: String, name: String): File {
        val shared = sharedDirectory(context)
        ReceivedFiles.pruneOld(shared)
        val directory = ReceivedFiles.directoryFor(shared, offerId)
        if (!directory.isDirectory && !directory.mkdirs()) throw IOException("the folder for a received file could not be made")
        directory.setLastModified(System.currentTimeMillis())
        return File(directory, ReceivedFiles.safeName(name))
    }

    /** Removes what an answered offer left in the cache. */
    fun forgetReceived(context: Context, offerId: String) = ReceivedFiles.delete(sharedDirectory(context), offerId)

    fun pruneReceived(context: Context) = ReceivedFiles.pruneOld(sharedDirectory(context))

    private fun sharedDirectory(context: Context) = File(context.cacheDir, SHARED_DIRECTORY)

    private fun extensionOf(name: String): String =
        name.substringAfterLast('.', "").filter { it.isLetterOrDigit() }.take(MAX_EXTENSION).ifEmpty { "bin" }

    private const val MAX_EXTENSION = 8
    private const val SHARED_DIRECTORY = "shared"
}
