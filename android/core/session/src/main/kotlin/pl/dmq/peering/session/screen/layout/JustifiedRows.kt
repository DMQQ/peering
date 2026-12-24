package pl.dmq.peering.session.screen.layout

/** Packs pictures of different shapes into rows that fill the width, each row as tall as its pictures allow. */
object JustifiedRows {
    data class Row(val indices: IntRange, val height: Double)

    /** A row that would shrink below this share of its target to take one more picture hands it to the next row. */
    private const val SHRINK_LIMIT = 0.74
    /** A row left short is stretched, but never past this share of its target. */
    private const val STRETCH_LIMIT = 1.25

    /** [targetHeights] is cycled row by row, so the layout is loose rather than a grid. */
    fun pack(aspects: List<Double>, width: Double, targetHeights: List<Double>, gap: Double): List<Row> {
        if (width <= 0 || targetHeights.isEmpty()) return emptyList()
        val rows = mutableListOf<Row>()
        var start = 0
        while (start < aspects.size) {
            val row = row(aspects, start, width, targetHeights[rows.size % targetHeights.size], gap)
            rows += row
            start = row.indices.last + 1
        }
        return rows
    }

    private fun row(aspects: List<Double>, start: Int, width: Double, target: Double, gap: Double): Row {
        var end = start
        var aspectSum = 0.0
        while (end < aspects.size) {
            val withNext = aspectSum + aspects[end]
            val natural = withNext * target + gap * (end - start)
            val overflows = natural >= width
            if (overflows && end > start && (width - gap * (end - start)) / withNext < target * SHRINK_LIMIT) break
            aspectSum = withNext
            end += 1
            if (overflows) break
        }
        val fitted = (width - gap * (end - start - 1)) / aspectSum
        return Row(start until end, minOf(fitted, target * STRETCH_LIMIT))
    }
}
