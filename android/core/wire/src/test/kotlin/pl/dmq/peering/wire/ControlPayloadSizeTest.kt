package pl.dmq.peering.wire

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class ControlPayloadSizeTest {
    @Test
    fun aPayloadAtTheLimitFitsAndOneByteMoreDoesNot() {
        assertTrue(ControlPayloadSize.fits(ByteArray(MAX_CONTROL_PAYLOAD)))
        assertFalse(ControlPayloadSize.fits(ByteArray(MAX_CONTROL_PAYLOAD + 1)))
    }

    @Test
    fun aSmallerLimitIsHonoured() {
        assertTrue(ControlPayloadSize.fits(ByteArray(10), limit = 10))
        assertFalse(ControlPayloadSize.fits(ByteArray(11), limit = 10))
    }

    @Test
    fun anIdentifierIsMeasuredInUtf8BytesNotCharacters() {
        val ascii = "a".repeat(ControlPayloadSize.IDENTIFIER_LIMIT)
        val accented = "é".repeat(ControlPayloadSize.IDENTIFIER_LIMIT / 2 + 1)

        assertTrue(ControlPayloadSize.fitsIdentifier(ascii))
        assertFalse(ControlPayloadSize.fitsIdentifier(ascii + "a"))
        assertFalse(ControlPayloadSize.fitsIdentifier(accented))
    }

    @Test
    fun anEmptyIdentifierFits() {
        assertTrue(ControlPayloadSize.fitsIdentifier(""))
    }

    @Test
    fun aLongNameIsShortenedToFitWithoutSplittingACharacter() {
        val clamped = ControlPayloadSize.clampedIdentifier("😀".repeat(100))

        assertTrue(ControlPayloadSize.fitsIdentifier(clamped))
        assertEquals(64, clamped.codePointCount(0, clamped.length))
    }

    @Test
    fun aNameThatFitsIsLeftAlone() {
        assertEquals("Pixel 9", ControlPayloadSize.clampedIdentifier("Pixel 9"))
    }
}
