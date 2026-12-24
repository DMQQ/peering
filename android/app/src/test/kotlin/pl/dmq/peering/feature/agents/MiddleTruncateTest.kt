package pl.dmq.peering.feature.agents

import org.junit.Assert.assertEquals
import org.junit.Test

class MiddleTruncateTest {
    @Test
    fun aLongNameKeepsBothEndsWithinTheLimit() {
        assertEquals("abc…ghij", middleTruncated("abcdefghij", 8))
        assertEquals("short", middleTruncated("short", 8))
    }
}
