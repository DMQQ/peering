package pl.dmq.peering.wire

import kotlinx.serialization.decodeFromString
import kotlinx.serialization.encodeToString
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class SkipsUnknownMessagesTest {
    private val clientHello = ClientHello("c", "Phone", PROTOCOL_VERSION, wantsPairing = false)
    private val serverHello = ServerHello("s", "Mac", PROTOCOL_VERSION, alreadyPaired = true)

    @Test
    fun aHelloFromBeforeTheFieldStillDecodesAndReadsAsNotSkipping() {
        val client = WireJson.decodeFromString<ClientHello>("""{"clientID":"c","clientName":"Phone","protocolVersion":21,"wantsPairing":false}""")
        val server = WireJson.decodeFromString<ServerHello>("""{"serverID":"s","hostName":"Mac","protocolVersion":21,"alreadyPaired":true}""")

        assertNull(client.skipsUnknownMessages)
        assertNull(server.skipsUnknownMessages)
    }

    @Test
    fun aHelloThatDoesNotSaySendsNoKeyForIt() {
        assertFalse(WireJson.encodeToString(clientHello).contains("skipsUnknownMessages"))
        assertFalse(WireJson.encodeToString(serverHello).contains("skipsUnknownMessages"))
    }

    @Test
    fun theFieldSurvivesTheWireOnBothHellos() {
        val client = WireJson.encodeToString(clientHello.copy(skipsUnknownMessages = true))
        val server = WireJson.encodeToString(serverHello.copy(skipsUnknownMessages = true))

        assertTrue(client, client.contains("\"skipsUnknownMessages\":true"))
        assertEquals(true, WireJson.decodeFromString<ClientHello>(client).skipsUnknownMessages)
        assertEquals(true, WireJson.decodeFromString<ServerHello>(server).skipsUnknownMessages)
        assertEquals(false, WireJson.decodeFromString<ServerHello>(WireJson.encodeToString(serverHello.copy(skipsUnknownMessages = false))).skipsUnknownMessages)
    }
}
