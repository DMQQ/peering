package pl.dmq.peering.wire

import kotlinx.serialization.decodeFromString
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class QuitApplicationWireTest {
    @Test
    fun theCommandTravelsAsItsDocumentedJsonAndDecodesBack() {
        val command = QuitApplication("com.apple.Safari")
        assertTrue(jsonEquals(command.toJson(), """{"quitApplication":{"bundleIdentifier":"com.apple.Safari"}}"""))
        assertEquals(command, RemoteCommand.parse(command.toJson()))
    }

    @Test
    fun aHelloThatDoesNotMentionItReadsAsNo() {
        val hello = WireJson.decodeFromString<ServerHello>("""{"serverID":"a","hostName":"b","protocolVersion":1,"alreadyPaired":true}""")
        assertNull(hello.quitsApplications)
    }

    @Test
    fun aNoticeCarriesTheHostsOwnWordsWhenItHasThem() {
        val notice = WireJson.decodeFromString<NoticePayload>("""{"message":"m","code":"prompt-outside-picture","promptText":"Safari wants to make changes."}""")
        assertEquals("Safari wants to make changes.", notice.promptText)
        assertNull(WireJson.decodeFromString<NoticePayload>("""{"message":"m"}""").promptText)
    }
}
