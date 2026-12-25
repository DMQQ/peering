package pl.dmq.peering.ui.kit

import androidx.compose.ui.unit.dp
import org.junit.Assert.assertEquals
import org.junit.Test

class MacMetricsTest {
    @Test
    fun aThumbnailSizedMacHasASquareScreenRatherThanANegativeCorner() {
        assertEquals(0.dp, MacMetrics.screenCorner(lidWidth = 22.dp, bezel = 1.dp))
    }

    @Test
    fun aLargeMacRoundsItsScreenInsideTheLid() {
        assertEquals(5.dp, MacMetrics.screenCorner(lidWidth = 300.dp, bezel = 4.dp))
    }
}
