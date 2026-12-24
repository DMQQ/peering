package pl.dmq.peering.feature.settings

import java.io.File

/**
 * The app's own log lines, kept on the phone for the export in Help. Two files take turns, so the oldest lines
 * are dropped without rewriting anything. Guarded by this object's lock.
 */
class LogArchive(private val directory: File, private val maximumBytes: Long = 4_000_000) {
    private val current get() = File(directory, "current.log")
    private val previous get() = File(directory, "previous.log")

    @Synchronized
    fun append(line: String) {
        directory.mkdirs()
        val bytes = "$line\n".toByteArray()
        if (current.length() + bytes.size > maximumBytes / 2) {
            previous.delete()
            current.renameTo(previous)
        }
        current.appendBytes(bytes)
    }

    @Synchronized
    fun contents(): String = listOf(previous, current).filter { it.exists() }.joinToString("") { it.readText() }

    fun export(header: String): String = "$header\n\n--- log ---\n${contents()}"

    @Synchronized
    fun clear() {
        listOf(previous, current).forEach { check(!it.exists() || it.delete()) { "the log could not be removed" } }
    }
}

private val ADDRESS = Regex("""\b(?:\d{1,3}\.){3}\d{1,3}\b|(?<![\w:])(?:[0-9a-fA-F]{0,4}:){3,7}[0-9a-fA-F]{0,4}(?:%\w+)?""")

/** A release build's archive names no address: a shared log goes to someone else. */
internal fun redactAddresses(message: String): String = ADDRESS.replace(message, "<private>")
