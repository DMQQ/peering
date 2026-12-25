package pl.dmq.peering.session.path

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.session.ports.PeerAddress
import pl.dmq.peering.session.relay.DirectPathState

class AddressingTest {
    @Test
    fun addressesAreSortedByScopeAndNamesAreNeverLookedUp() {
        assertEquals(AddressScope.LOOPBACK, AddressScope.of("::1"))
        assertEquals(AddressScope.LINK_LOCAL, AddressScope.of("fe80::1%wlan0"))
        assertEquals(AddressScope.PRIVATE_NETWORK, AddressScope.of("::ffff:10.0.0.2"))
        assertEquals(AddressScope.PRIVATE_NETWORK, AddressScope.of("100.72.1.9"))
        assertEquals(AddressScope.GLOBAL, AddressScope.of("2a01:4f9:3b:3b91::190"))
        assertNull(AddressScope.of("ff02::1"))
        assertNull(AddressScope.of("relay.example"))
    }

    @Test
    fun theSameAddressWrittenTwoWaysParsesEqual() {
        assertEquals(Candidate.parse("[2001:db8::1]:5"), Candidate.parse("2001:0db8:0:0:0:0:0:1:5"))
        assertEquals(PeerAddress("10.0.0.2", 9), Candidate.parse("::ffff:10.0.0.2:9"))
        for (refused in listOf("", "192.168.1.20", "192.168.1.20:0", "192.168.1.20:70000", "host.local:5", ":5")) {
            assertNull(refused, Candidate.parse(refused))
        }
    }

    @Test
    fun aCarrierGradeAddressIsTailscaleOnlyWhenThePhoneIsOnIt() {
        val address = address("100.72.1.9:1")
        assertEquals(PathKind.LAN, Candidate.announced(address, onTailnet = false)?.kind)
        assertEquals(PathKind.TAILNET, Candidate.announced(address, onTailnet = true)?.kind)
        assertTrue(HostCandidates.onTailnet(listOf(InterfaceAddress("tun0", "100.72.1.9"))))
        assertFalse(HostCandidates.onTailnet(listOf(InterfaceAddress("wlan0", "100.72.1.9"))))
    }

    @Test
    fun thePhoneOffersItsGlobalIpv6OnlySendingAddressFirstAndAtMostFour() {
        val addresses = (1..6).map { InterfaceAddress("rmnet0", "2001:db8:2::$it") } +
            listOf(InterfaceAddress("wlan0", "192.168.1.30"), InterfaceAddress("tun0", "2001:db8:9::1"), InterfaceAddress("wlan0", "fe80::1%wlan0"))
        val offered = HostCandidates.select(addresses, port = 60_000, sendingFrom = "2001:db8:2::5")
        assertEquals(listOf("5", "1", "2", "3").map { "2001:db8:2:0:0:0:0:$it:60000" }, offered)
    }

    @Test
    fun anEchoAnswerCountsOnlyWhenItCarriesBackTheQuestion() {
        val question = DirectProbe.request { ByteArray(it) { index -> index.toByte() } }
        val answer = checkNotNull(DirectProbe.reply(question))
        assertEquals(0.toByte(), question[0])
        assertEquals(12, question.size)
        assertTrue(DirectProbe.answers(answer, question))
        assertFalse(DirectProbe.answers(answer, DirectProbe.request { ByteArray(it) }))
        assertNull(DirectProbe.reply(answer))
        assertArrayEquals(byteArrayOf(0, 0x50, 0x51, 2), answer.copyOf(4))
    }

    @Test
    fun aVerdictNamesWhyAndIsNotTakenBackByALaterLookUp() {
        assertEquals(DirectPathState.GaveUp(null), DirectPathState.NoAddress.verdict())
        assertEquals(DirectPathState.GaveUp(PEER), DirectPathState.Probing(PEER).verdict())
        assertEquals(DirectPathState.Open(PEER), DirectPathState.Open(PEER).verdict())
        assertNull(DirectPathState.GaveUp(PEER).updated(DirectPathState.Probing(PEER)))
        assertNull(DirectPathState.Open(PEER).updated(DirectPathState.Probing(PEER)))
        assertEquals(DirectPathState.NotTried, DirectPathState.Open(PEER).updated(DirectPathState.NotTried))
    }
}
