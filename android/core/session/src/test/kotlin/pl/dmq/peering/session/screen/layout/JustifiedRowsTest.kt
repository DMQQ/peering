package pl.dmq.peering.session.screen.layout

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class JustifiedRowsTest {
    private fun pack(aspects: List<Double>, width: Double, heights: List<Double> = listOf(100.0), gap: Double = 8.0) =
        JustifiedRows.pack(aspects, width, heights, gap)

    @Test
    fun `a full row is scaled so its pictures and gaps are exactly the width`() {
        val first = pack(List(6) { 1.6 }, 300.0).first()
        val count = first.indices.count()

        assertEquals(300.0, count * 1.6 * first.height + 8 * (count - 1), 0.001)
    }

    @Test
    fun `every picture lands in exactly one row in order`() {
        val aspects = listOf(0.5, 2.4, 1.6, 1.0, 0.8, 1.7, 1.3, 0.6, 2.0)
        val rows = pack(aspects, 320.0, listOf(90.0, 120.0, 80.0))

        assertEquals(aspects.indices.toList(), rows.flatMap { it.indices.toList() })
    }

    @Test
    fun `a lone picture is not stretched into a banner`() {
        assertEquals(listOf(JustifiedRows.Row(0 until 1, 125.0)), pack(listOf(2.4), 320.0))
    }

    @Test
    fun `a wide picture that would crush the row starts the next row`() {
        val rows = pack(listOf(1.0, 1.0, 2.4, 1.0), 240.0)

        assertEquals(0 until 2, rows[0].indices)
        assertTrue(2 in rows[1].indices)
    }

    @Test
    fun `rows take their target heights in turn`() {
        val rows = pack(List(12) { 1.0 }, 200.0, listOf(60.0, 100.0), gap = 0.0)

        assertTrue(rows.size >= 3)
        assertTrue(rows[0].height < rows[1].height)
    }

    @Test
    fun `nothing to pack gives no rows`() {
        assertTrue(pack(emptyList(), 300.0).isEmpty())
        assertTrue(pack(listOf(1.0), 0.0).isEmpty())
    }

    @Test
    fun `a picture wider than the whole row is shrunk to the width`() {
        assertEquals(150.0, pack(listOf(2.5), 150.0)[0].height * 2.5, 0.001)
    }

    @Test
    fun `two wide pictures each get a row`() {
        assertEquals(listOf(0 until 1, 1 until 2), pack(listOf(2.5, 2.5), 200.0).map { it.indices })
    }
}
