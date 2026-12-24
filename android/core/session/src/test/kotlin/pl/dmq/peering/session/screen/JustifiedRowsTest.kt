package pl.dmq.peering.session.screen

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class JustifiedRowsTest {
    private fun pack(aspects: List<Float>, width: Float, targets: List<Float> = listOf(100f), gap: Float = 8f) =
        JustifiedRows.pack(aspects, width, targets, gap)

    @Test
    fun aFullRowIsScaledSoPicturesAndGapsAreExactlyTheWidth() {
        val first = pack(List(6) { 1.6f }, width = 300f).first()
        val used = first.indices.count() * 1.6f * first.height + 8f * (first.indices.count() - 1)

        assertEquals(300f, used, 0.001f)
    }

    @Test
    fun everyPictureLandsInExactlyOneRowInOrder() {
        val aspects = listOf(0.5f, 2.4f, 1.6f, 1.0f, 0.8f, 1.7f, 1.3f, 0.6f, 2.0f)
        val rows = pack(aspects, width = 320f, targets = listOf(90f, 120f, 80f))

        assertEquals(aspects.indices.toList(), rows.flatMap { it.indices.toList() })
    }

    @Test
    fun aLonePictureIsNotStretchedIntoABanner() {
        assertEquals(listOf(JustifiedRows.Row(0..0, 125f)), pack(listOf(2.4f), width = 320f))
    }

    @Test
    fun aWidePictureThatWouldCrushTheRowStartsTheNextRow() {
        val rows = pack(listOf(1.0f, 1.0f, 2.4f, 1.0f), width = 240f)

        assertEquals(0..1, rows[0].indices)
        assertTrue(2 in rows[1].indices)
    }

    @Test
    fun rowsTakeTheirTargetHeightsInTurn() {
        val rows = pack(List(12) { 1.0f }, width = 200f, targets = listOf(60f, 100f), gap = 0f)

        assertTrue(rows.size >= 3)
        assertTrue(rows[0].height < rows[1].height)
    }

    @Test
    fun nothingToPackGivesNoRows() {
        assertTrue(pack(emptyList(), width = 300f).isEmpty())
        assertTrue(pack(listOf(1f), width = 0f).isEmpty())
    }

    @Test
    fun aPictureWiderThanTheRowIsShrunkToTheWidth() {
        assertEquals(150f, pack(listOf(2.5f), width = 150f).first().height * 2.5f, 0.001f)
    }

    @Test
    fun twoWidePicturesEachGetARow() {
        assertEquals(listOf(0..0, 1..1), pack(listOf(2.5f, 2.5f), width = 200f).map { it.indices })
    }
}
