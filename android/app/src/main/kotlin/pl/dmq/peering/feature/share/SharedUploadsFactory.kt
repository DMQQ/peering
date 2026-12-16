package pl.dmq.peering.feature.share

import android.content.Context
import androidx.core.content.FileProvider
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import pl.dmq.peering.session.files.TransferLimits
import java.io.File

/** The app's shared uploads: copies kept in their own cache folder and read back through the app's file provider. */
internal fun sharedUploadsFor(context: Context, scope: CoroutineScope): SharedUploads {
    val staging = SharedStaging(
        folder = File(context.cacheDir, INCOMING_FOLDER),
        content = ResolverSharedContent(context.contentResolver),
        addressOf = { FileProvider.getUriForFile(context, "${context.packageName}.shared", it).toString() },
        perFileLimit = TransferLimits.MAXIMUM_PHONE_UPLOAD_BYTES,
        totalLimit = TransferLimits.MAXIMUM_PHONE_UPLOAD_BYTES * FILES_AT_THE_LIMIT,
    )
    return SharedUploads(staging, scope, Dispatchers.IO)
}

/** The folder under the cache that incoming shares are copied into; it must match shared_file_paths.xml. */
private const val INCOMING_FOLDER = "incoming-shares"

/** The copies held at once may add up to this many files of the largest size. */
private const val FILES_AT_THE_LIMIT = 4
