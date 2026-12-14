package pl.dmq.peering.session.connection

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.wire.ClientHello
import pl.dmq.peering.wire.ControlPayloadSize

class HelloNameLimitTest {
    private fun hello(name: String): ClientHello {
        val config = ClientConfig(clientId = "id", clientName = name, dialledHostId = null, serverKey = ByteArray(65))
        return HandshakeFrames.decode(HandshakeFrames.clientHello(config, knowsHost = true), ClientHello.serializer())!!
    }

    @Test
    fun aDeviceNameLongerThanTheMacAllowsIsShortenedInsteadOfRefused() {
        assertTrue(ControlPayloadSize.fitsIdentifier(hello("p".repeat(1000)).clientName))
    }

    @Test
    fun aShortDeviceNameIsSentAsIs() {
        assertEquals("Pixel 9", hello("Pixel 9").clientName)
    }
}
