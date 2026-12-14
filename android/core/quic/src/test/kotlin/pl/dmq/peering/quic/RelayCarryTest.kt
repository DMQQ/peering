package pl.dmq.peering.quic

import java.net.InetSocketAddress
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class RelayCarryTest {
    private class Opened : PacketCarrier {
        val sent = mutableListOf<ByteArray>()
        override var isClosed = false
        override fun send(packet: ByteArray) {
            sent += packet
        }
        override fun close() {
            isClosed = true
        }
    }

    private val route = RelayRoute(InetSocketAddress("127.0.0.1", 4000), ByteArray(16) { 1 }, InetSocketAddress("127.0.0.1", 4001))
    private val pings = mutableListOf<ByteArray>()
    private val opened = mutableListOf<Opened>()
    private val onPackets = mutableListOf<(ByteArray) -> Unit>()
    private val carry = RelayCarry(
        route,
        sendUdp = { pings += it },
        wake = {},
        openCarrier = { _, _, onPacket, _ -> Opened().also(opened::add).also { onPackets += onPacket } },
    )

    @Test
    fun aRelayThatAnswersThePingNeverGetsATcpCarrier() {
        carry.probe(0.0)
        carry.tick(0.0)
        assertTrue(carry.consumes(RelayStreamFrames.PONG, RelayStreamFrames.PONG.size))
        carry.tick(2.0)

        assertFalse(carry.carrying)
        assertTrue(opened.isEmpty())
    }

    @Test
    fun aRelayThatStaysSilentGetsATcpCarrierAtTheDeadlineWithABareTokenBind() {
        carry.probe(0.0)
        carry.tick(0.0)
        carry.tick(1.4)
        assertFalse(carry.carrying)
        carry.tick(1.5)

        assertTrue(carry.carrying)
        assertEquals(1, opened.single().sent.size)
        assertEquals(0, opened.single().sent.single().size)
    }

    @Test
    fun anyOtherPacketFromTheRelayShowsUdpWorksAndKeepsTcpClosed() {
        carry.probe(0.0)
        carry.tick(0.0)
        assertFalse(carry.consumes(ByteArray(40), 40))
        carry.tick(2.0)

        assertTrue(opened.isEmpty())
    }

    @Test
    fun anEmptyFrameFromTheRelayIsNotHandedToTheConnection() {
        carry.probe(0.0)
        carry.tick(1.5)
        onPackets.single()(ByteArray(0))
        onPackets.single()(byteArrayOf(7))

        val received = mutableListOf<ByteArray>()
        carry.takeArrived(received::add)

        assertEquals(1, received.size)
    }
}
