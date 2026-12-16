package pl.dmq.peering.feature.share

import android.content.ContentResolver
import android.net.Uri
import android.provider.OpenableColumns
import java.io.IOException
import java.io.InputStream

/** Reads shared documents through the system's content resolver, which is where the sender's grant is honoured. */
internal class ResolverSharedContent(private val resolver: ContentResolver) : SharedContent {
    override fun nameOf(address: String): String? = try {
        resolver.query(Uri.parse(address), arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { cursor ->
            if (cursor.moveToFirst() && !cursor.isNull(0)) cursor.getString(0) else null
        }
    } catch (failure: SecurityException) {
        null
    } catch (failure: IllegalArgumentException) {
        null
    }

    override fun open(address: String): InputStream =
        resolver.openInputStream(Uri.parse(address)) ?: throw IOException("the sender offered nothing to read")
}
