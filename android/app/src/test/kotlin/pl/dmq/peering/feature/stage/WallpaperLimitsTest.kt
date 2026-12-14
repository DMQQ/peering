package pl.dmq.peering.feature.stage

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class WallpaperLimitsTest {
    @Test
    fun aPictureWithNoSizeIsRejected() {
        assertFalse(WallpaperLimits.accepts(0, 100))
        assertFalse(WallpaperLimits.accepts(100, -1))
    }

    @Test
    fun aPictureOverSixteenMillionPixelsIsRejectedAndOneJustUnderIsKept() {
        assertFalse(WallpaperLimits.accepts(20_000, 20_000))
        assertFalse(WallpaperLimits.accepts(Int.MAX_VALUE, Int.MAX_VALUE))
        assertTrue(WallpaperLimits.accepts(4_000, 4_000))
    }

    @Test
    fun aLargePictureIsSubsampledToTheStageSizeAndASmallOneIsNot() {
        assertEquals(1, WallpaperLimits.sampleSize(1_280))
        assertEquals(4, WallpaperLimits.sampleSize(5_000))
    }
}
