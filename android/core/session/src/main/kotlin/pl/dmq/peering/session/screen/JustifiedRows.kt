package pl.dmq.peering.session.screen

/** Packs pictures of different shapes into rows that fill the width, each row as tall as its pictures allow. */
object JustifiedRows {
    data class Row(val indices: IntRange, val height: Float)

    /** A row that would shrink below this share of its target to take one more picture hands it to the next row. */
    private const val SHRINK_LIMIT = 0.74f

    /** A short row is stretched, never past this share of its target, so a lone picture is not a banner. */
    private const val STRETCH_LIMIT = 1.25f

    /** [targetHeights] is cycled row by row. */
    fun pack(aspects: List<Float>, width: Float, targetHeights: List<Float>, gap: Float): List<Row> {
        if (width <= 0f || targetHeights.isEmpty()) return emptyList()
        val rows = mutableListOf<Row>()
        var start = 0
        while (start < aspects.size) {
            val target = targetHeights[rows.size % targetHeights.size]
            val end = rowEnd(aspects, start, width, target, gap)
            val fitted = (width - gap * (end - start - 1)) / aspects.subList(start, end).sum()
            rows += Row(start until end, minOf(fitted, target * STRETCH_LIMIT))
            start = end
        }
        return rows
    }

    private fun rowEnd(aspects: List<Float>, start: Int, width: Float, target: Float, gap: Float): Int {
        var end = start
        var sum = 0f
        while (end < aspects.size) {
            val withNext = sum + aspects[end]
            val natural = withNext * target + gap * (end - start)
            if (natural >= width && end > start && (width - gap * (end - start)) / withNext < target * SHRINK_LIMIT) break
            sum = withNext
            end++
            if (natural >= width) break
        }
        return end
    }
}
