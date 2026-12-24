package pl.dmq.peering

import android.util.Log
import java.time.Instant
import pl.dmq.peering.feature.settings.redactAddresses

/**
 * The one place the app logs from. A release build writes nothing to logcat; what it keeps for the export in Help
 * carries no address and no more of a cause than its kind.
 */
internal object DebugLog {
    /** Where lines are kept for the export; null until the application has set it. */
    @Volatile
    var archive: ((line: String) -> Unit)? = null

    fun d(tag: String, message: () -> String) {
        if (BuildConfig.DEBUG) Log.d(tag, message())
        keep("D", tag, message, cause = null)
    }

    fun w(tag: String, message: () -> String, cause: Throwable? = null) {
        if (BuildConfig.DEBUG) Log.w(tag, message(), cause)
        keep("W", tag, message, cause)
    }

    private fun keep(level: String, tag: String, message: () -> String, cause: Throwable?) {
        val sink = archive ?: return
        val detail = cause?.let { " (${it.javaClass.simpleName})" }.orEmpty()
        val text = "${message()}$detail"
        sink("${Instant.now()} $level $tag: ${if (BuildConfig.DEBUG) text else redactAddresses(text)}")
    }
}
