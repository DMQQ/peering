package pl.dmq.peering.session.clipboard

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class KnownPhoneTextTest {
    private val known = KnownPhoneText()

    @Test
    fun theTextIsKnownForTheClipItWasReadFrom() {
        known.remember(stamp = 10, text = "hello")

        assertEquals("hello", known.textFor(10))
    }

    @Test
    fun aNewerClipHidesTheTextUntilItIsReadAgain() {
        known.remember(stamp = 10, text = "hello")

        assertNull(known.textFor(11))
    }

    @Test
    fun nothingIsKnownBeforeARead() {
        assertNull(known.textFor(0))
    }
}
