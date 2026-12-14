package pl.dmq.peering.session.connection

import org.junit.Assert.assertEquals
import org.junit.Test
import pl.dmq.peering.session.connection.LatencyQuality.Fair
import pl.dmq.peering.session.connection.LatencyQuality.Good
import pl.dmq.peering.session.connection.LatencyQuality.Poor

class LatencyQualityTest {
    @Test
    fun theBandsAreWhereTheColourSaidTheyWere() {
        assertEquals(Good, LatencyQuality.of(8.0))
        assertEquals(Good, LatencyQuality.of(39.0))
        assertEquals(Fair, LatencyQuality.of(40.0))
        assertEquals(Fair, LatencyQuality.of(199.0))
        assertEquals(Poor, LatencyQuality.of(200.0))
        assertEquals(Poor, LatencyQuality.of(812.0))
    }

    @Test
    fun aConnectionThatIsBehavingSaysNothingAtAll() {
        assertEquals(listOf(true, false, false), LatencyQuality.entries.map { it.isSilent })
    }
}
