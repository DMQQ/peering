package pl.dmq.peering.session.screen.dock

/** Splits the dock's controls into pages that are all about as full as each other. */
object DockPaging {
    /** Order is kept, no page holds more than [size], and no two pages differ by more than one. */
    fun <T> pages(items: List<T>, size: Int): List<List<T>> {
        if (items.isEmpty() || size <= 0) return emptyList()
        val count = (items.size + size - 1) / size
        var start = 0
        return (0 until count).map { page ->
            val length = items.size / count + if (page < items.size % count) 1 else 0
            items.subList(start, start + length).also { start += length }
        }
    }
}
