package pl.dmq.peering.quic

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class RelayStreamTest {
    @Test
    fun aLengthIsTwoBytesBigEndian() {
        assertArrayEquals(byteArrayOf(1, 44), RelayStreamFrames.frame(ByteArray(300)).copyOf(2))
    }

    @Test
    fun aFrameSplitAcrossReadsIsHeldUntilItIsWhole() {
        val decoder = RelayStreamFrames.Decoder()
        val framed = RelayStreamFrames.frame("split across reads".toByteArray())

        assertTrue(decoder.append(framed.copyOf(1)).isEmpty())
        assertTrue(decoder.append(framed.copyOfRange(1, 9)).isEmpty())
        assertEquals("split across reads", String(decoder.append(framed.copyOfRange(9, framed.size)).single()))
    }

    @Test
    fun severalFramesInOneReadComeOutInOrderAndAnEmptyOneIsKept() {
        val decoder = RelayStreamFrames.Decoder()
        val bytes = RelayStreamFrames.frame("one".toByteArray()) + RelayStreamFrames.frame(ByteArray(0)) +
            RelayStreamFrames.frame("three".toByteArray()) + RelayStreamFrames.frame("unfinished".toByteArray()).copyOf(4)

        assertEquals(listOf("one", "", "three"), decoder.append(bytes).map { String(it) })
    }

    @Test
    fun pingsGoOutAtZeroPointFourAndPointEightSecondsAndStopOnceAnswered() {
        val check = RelayReachability(startedAt = 10.0)

        assertTrue(check.pingDue(10.0))
        assertTrue(!check.pingDue(10.2))
        assertTrue(check.pingDue(10.4))
        check.answered()
        assertTrue(!check.pingDue(10.8))
    }

    @Test
    fun silenceFromTheRelayDecidesForTcpAtOnePointFiveSeconds() {
        val check = RelayReachability(startedAt = 0.0)

        assertEquals(RelayReachability.Verdict.Waiting, check.verdict(1.4))
        assertEquals(RelayReachability.Verdict.CarryOverTcp, check.verdict(1.5))
    }

    @Test
    fun anyPacketFromTheRelayShowsUdpWorksEvenWithoutAPong() {
        val check = RelayReachability(startedAt = 0.0)
        check.heardFromRelay()

        assertEquals(RelayReachability.Verdict.Udp, check.verdict(5.0))
    }
}
