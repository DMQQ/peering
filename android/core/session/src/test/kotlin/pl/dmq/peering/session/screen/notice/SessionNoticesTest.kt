package pl.dmq.peering.session.screen.notice

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.wire.CaptureSource
import pl.dmq.peering.wire.NoticeCode
import pl.dmq.peering.wire.NoticePayload

class SessionNoticesTest {
    private val locked = NoticePayload(message = "This Mac is locked.", code = NoticeCode.ScreenLocked.wireName, lockedDisplayID = 7)
    private val prompt = NoticePayload(message = "A password.", code = NoticeCode.PromptOutsidePicture.wireName, promptDisplayID = 3)

    private fun layer(notice: NoticePayload?, viewed: Long = 1, keyboard: Boolean = false, sheet: Boolean = false) =
        HostNoticeLayer.of(notice, CaptureSource.Display(viewed), keyboard, sheet)

    @Test
    fun `a locked computer offers Unlock and says where its lock screen is`() {
        val elsewhere = layer(locked)!!
        val viewed = layer(locked, viewed = 7)!!

        assertEquals(listOf(HostNoticeButton.UNLOCK), elsewhere.buttons)
        assertEquals(7L, elsewhere.displayId)
        assertEquals(LockHint.ELSEWHERE, elsewhere.hint)
        assertEquals(LockHint.TAP_UNLOCK, viewed.hint)
    }

    @Test
    fun `a password window offers the password and the whole screen`() {
        val shown = layer(prompt)!!

        assertEquals(listOf(HostNoticeButton.ENTER_PASSWORD, HostNoticeButton.SHOW_WHOLE_SCREEN), shown.buttons)
        assertEquals(3L, shown.displayId)
        assertNull(shown.hint)
    }

    @Test
    fun `a condition nothing can be done about has no button`() {
        val asleep = NoticePayload(message = "Asleep.", code = NoticeCode.ScreenAsleep.wireName)

        assertTrue(layer(asleep)!!.buttons.isEmpty())
    }

    @Test
    fun `the layer steps aside while the password is being typed`() {
        assertNull(layer(locked, sheet = true))
        assertNull(layer(prompt, sheet = true))
        assertNull(layer(locked, viewed = 7, keyboard = true))
        assertEquals(LockHint.ELSEWHERE, layer(locked, keyboard = true)?.hint)
    }

    @Test
    fun `a notice without words shows nothing`() {
        assertNull(layer(null))
        assertNull(layer(NoticePayload(lockedDisplayID = 7)))
    }

    @Test
    fun `a stream is paused only when a ready session that is not reconnecting has no video`() {
        assertTrue(PausedStream.isDue(ready = true, reconnecting = false, streaming = false))
        assertEquals(false, PausedStream.isDue(ready = false, reconnecting = false, streaming = false))
        assertEquals(false, PausedStream.isDue(ready = true, reconnecting = true, streaming = false))
        assertEquals(false, PausedStream.isDue(ready = true, reconnecting = false, streaming = true))
    }
}
