package pl.dmq.peering.wire

import kotlinx.serialization.decodeFromString
import kotlinx.serialization.encodeToString
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class NoticeCodeTest {
    @Test
    fun aKnownCodeIsReadFromThePayloadAndAnUnknownOrMissingOneIsNull() {
        assertEquals(NoticeCode.CaptureRecoveryFailed, NoticePayload("m", code = "capture-recovery-failed").knownCode)
        assertNull(NoticePayload("m", code = "from-a-newer-host").knownCode)
        assertNull(NoticePayload("m").knownCode)
    }

    @Test
    fun everyCodeIsUniqueAndSurvivesTheWire() {
        assertEquals(NoticeCode.entries.size, NoticeCode.entries.map { it.wireName }.toSet().size)
        for (code in NoticeCode.entries) {
            val json = WireJson.encodeToString(NoticePayload("m", code = code.wireName))
            assertEquals(code, WireJson.decodeFromString<NoticePayload>(json).knownCode)
        }
    }

    @Test
    fun aNoticeFromBeforeTheCodeFieldStillDecodes() {
        val notice = WireJson.decodeFromString<NoticePayload>("""{"message":"This Mac is locked.","symbol":"lock.fill","lockedDisplayID":1}""")
        assertNull(notice.code)
        assertEquals("This Mac is locked.", notice.message)
    }

    @Test
    fun thePromptCodeHasAStableWireName() {
        assertEquals("prompt-outside-picture", NoticeCode.PromptOutsidePicture.wireName)
        assertEquals(NoticeCode.PromptOutsidePicture, NoticePayload("m", code = "prompt-outside-picture").knownCode)
    }

    @Test
    fun aNoticeWithoutThePromptDisplayStillDecodes() {
        assertNull(WireJson.decodeFromString<NoticePayload>("""{"message":"m","code":"screen-asleep"}""").promptDisplayID)
    }
}
