package pl.dmq.peering.session.screen.dock

import pl.dmq.peering.session.ports.KeyValueStore

/** How often each of one computer's apps was opened from this phone, so the dock can lead with the ones reached for most. */
class ApplicationUsage(private val store: KeyValueStore, hostId: String) {
    private val key = "application_usage.$hostId"

    val counts: Map<String, Int>
        get() = store.read(key).orEmpty().lineSequence().mapNotNull(::parse).toMap()

    fun record(bundleIdentifier: String) {
        val before = counts
        val next = before + (bundleIdentifier to ((before[bundleIdentifier] ?: 0) + 1))
        store.write(key, next.entries.joinToString("\n") { "${it.key}$SEPARATOR${it.value}" })
    }

    fun clear() = store.remove(key)

    private fun parse(line: String): Pair<String, Int>? {
        val at = line.lastIndexOf(SEPARATOR)
        if (at <= 0) return null
        return line.substring(0, at) to (line.substring(at + 1).toIntOrNull() ?: return null)
    }

    private companion object {
        const val SEPARATOR = '\t'
    }
}
