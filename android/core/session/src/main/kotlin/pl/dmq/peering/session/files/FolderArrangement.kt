package pl.dmq.peering.session.files

import pl.dmq.peering.wire.RemoteDirectoryEntry
import java.text.Collator
import java.time.Instant
import java.time.ZoneId

/**
 * How a folder listing is ordered and narrowed on the phone. Folders stay above files whatever the order, and the
 * default hands back the computer's own order untouched.
 */
data class FolderArrangement(
    val order: Order = Order.NAME,
    val descending: Boolean = false,
    val modifiedToday: Boolean = false,
    val largeOnly: Boolean = false,
) {
    enum class Order { NAME, MODIFIED, SIZE, KIND }

    val isNarrowing: Boolean get() = modifiedToday || largeOnly

    /** [nowSeconds] and the entry dates count from 2001-01-01, as the wire does. */
    fun admits(entry: RemoteDirectoryEntry, nowSeconds: Double, zone: ZoneId): Boolean {
        if (modifiedToday) {
            val modified = entry.modified ?: return false
            if (day(modified, zone) != day(nowSeconds, zone)) return false
        }
        // A folder has no size of its own, so the size chip leaves folders out.
        return !largeOnly || (!entry.isDirectory && entry.size >= LARGE_THRESHOLD)
    }

    fun apply(entries: List<RemoteDirectoryEntry>, nowSeconds: Double, zone: ZoneId): List<RemoteDirectoryEntry> {
        val kept = if (isNarrowing) entries.filter { admits(it, nowSeconds, zone) } else entries
        if (order == Order.NAME && !descending) return kept
        val (folders, files) = kept.partition { it.isDirectory }
        // Ordering folders by their zero size would scramble them, so they fall back to the name.
        return sorted(folders, if (order == Order.SIZE) Order.NAME else order) + sorted(files, order)
    }

    private fun sorted(group: List<RemoteDirectoryEntry>, key: Order): List<RemoteDirectoryEntry> {
        val byName = nameOrder()
        val comparator: Comparator<RemoteDirectoryEntry> = when (key) {
            Order.NAME -> byName
            Order.MODIFIED -> compareBy<RemoteDirectoryEntry, Double?>(nullsLast()) { it.modified }.then(byName)
            Order.SIZE -> compareBy<RemoteDirectoryEntry> { it.size }.then(byName)
            Order.KIND -> compareBy<RemoteDirectoryEntry> { FileKind.extensionOf(it.name) }.then(byName)
        }
        val ascending = group.sortedWith(comparator)
        if (!descending) return ascending
        if (key != Order.MODIFIED) return ascending.reversed()
        val (dated, undated) = ascending.partition { it.modified != null }
        return dated.reversed() + undated
    }

    private fun day(seconds: Double, zone: ZoneId) =
        Instant.ofEpochSecond(seconds.toLong() + APPLE_EPOCH_SECONDS).atZone(zone).toLocalDate()

    companion object {
        const val LARGE_THRESHOLD = 100L * 1_000_000
        const val APPLE_EPOCH_SECONDS = 978_307_200L

        /** As the Finder orders names: numbers by value, case ignored, by the phone's language. */
        private fun nameOrder(): Comparator<RemoteDirectoryEntry> {
            val collator = Collator.getInstance().apply { strength = Collator.SECONDARY }
            return Comparator { first, second -> naturalCompare(first.name, second.name, collator) }
        }

        private val runs = Regex("\\d+|\\D+")

        private fun naturalCompare(first: String, second: String, collator: Collator): Int {
            val one = runs.findAll(first).map { it.value }.toList()
            val other = runs.findAll(second).map { it.value }.toList()
            for ((a, b) in one.zip(other)) {
                val result = if (a[0].isDigit() && b[0].isDigit()) {
                    a.toBigInteger().compareTo(b.toBigInteger())
                } else {
                    collator.compare(a, b)
                }
                if (result != 0) return result
            }
            return one.size.compareTo(other.size)
        }
    }
}
