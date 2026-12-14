package pl.dmq.peering.quic

import java.net.InetSocketAddress
import java.util.concurrent.atomic.AtomicInteger
import org.junit.After
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.wire.Frame
import pl.dmq.peering.wire.MessageKind

class QuicLinkTest {
    private val host = TestIdentity("host")
    private val phone = TestIdentity("phone")
    private val links = mutableListOf<QuicLink>()
    private val relays = mutableListOf<FakeRelay>()

    @After
    fun tearDown() {
        links.forEach { it.close("test over") }
        relays.forEach(FakeRelay::close)
    }

    private class Pair(val phone: QuicLink, val phoneHears: Recorder, val host: QuicLink, val hostHears: Recorder)

    private fun connected(signer: KeystoreSigner = phone.signer()): Pair {
        val phoneChannel = loopbackChannel()
        val hostChannel = loopbackChannel()
        val hostHears = Recorder()
        val phoneHears = Recorder()
        val hostLink = QuicLink.serve(hostChannel, phoneChannel.address, null, host.certificate, host.pkcs8).also(links::add)
        hostLink.start(hostHears)
        val phoneLink = QuicLink.dial(phoneChannel, hostChannel.address, null, phone.certificate, signer).also(links::add)
        phoneLink.start(phoneHears)
        return Pair(phoneLink, phoneHears, hostLink, hostHears)
    }

    private fun frame(text: String, kind: MessageKind = MessageKind.Ping) = Frame(kind, text.toByteArray())

    @Test
    fun aPhoneWhoseKeyStaysInAKeystoreConnectsAndEachEndLearnsTheOthersCertificate() {
        val signatures = AtomicInteger()
        val pair = connected(phone.signer { signatures.incrementAndGet() })

        assertTrue(pair.phoneHears.awaitEstablished())
        assertTrue(pair.hostHears.awaitEstablished())

        assertArrayEquals(host.certificate, pair.phoneHears.peerCertificate)
        assertArrayEquals(phone.certificate, pair.hostHears.peerCertificate)
        assertEquals("the keystore signed the handshake once", 1, signatures.get())
    }

    @Test
    fun framesCrossInBothDirectionsEachInTheOrderItWasSent() {
        val pair = connected()
        assertTrue(pair.phoneHears.awaitEstablished() && pair.hostHears.awaitEstablished())

        (1..50).forEach { pair.phone.send(frame("up $it")) }
        pair.host.send(frame("down", MessageKind.Command))

        val atHost = pair.hostHears.awaitFrames(50)
        assertEquals((1..50).map { "up $it" }, atHost.map { String(it.payload) })
        assertEquals(listOf(MessageKind.Command), pair.phoneHears.awaitFrames(1).map { it.kind })
    }

    @Test
    fun aPictureBiggerThanADatagramArrivesWholeBecauseTheNativeSideChunksAndReassemblesIt() {
        val pair = connected()
        assertTrue(pair.phoneHears.awaitEstablished() && pair.hostHears.awaitEstablished())
        val picture = Frame(MessageKind.VideoFrame, ByteArray(60_000) { (it % 251).toByte() })

        pair.host.send(picture)

        assertEquals(picture, pair.phoneHears.awaitFrames(1).single())
    }

    @Test
    fun aGoodbyeSentJustBeforeClosingReachesTheHostWhichSeesTheReason() {
        val pair = connected()
        assertTrue(pair.phoneHears.awaitEstablished() && pair.hostHears.awaitEstablished())

        pair.phone.send(Frame(MessageKind.Goodbye, ByteArray(0)))
        pair.phone.close("leaving")

        assertTrue(pair.hostHears.awaitClosed())
        assertTrue(pair.phoneHears.awaitClosed())
        assertEquals(listOf(MessageKind.Goodbye), pair.hostHears.frames.map { it.kind })
        assertEquals("leaving", pair.hostHears.closedReason)
        assertFalse("nothing can be sent once the link ended", pair.phone.send(frame("late")))
    }

    @Test
    fun aKeystoreThatFailsToSignEndsTheConnectionWithoutEverEstablishingIt() {
        val pair = connected(KeystoreSigner { null })

        assertTrue(pair.phoneHears.awaitClosed() || pair.hostHears.awaitClosed())
        assertEquals("the host never saw a certificate from it", null, pair.hostHears.peerCertificate)
    }

    @Test
    fun aKeystoreThatThrowsDoesNotTakeTheProcessDown() {
        val pair = connected(KeystoreSigner { throw IllegalStateException("the keystore is locked") })

        assertTrue(pair.phoneHears.awaitClosed() || pair.hostHears.awaitClosed())
    }

    @Test
    fun aSessionThroughARelayCarriesItsTokenOnEveryPacketAndStillConnects() {
        val hostToken = ByteArray(16) { 0x11 }
        val phoneToken = ByteArray(16) { 0x22 }
        val relay = FakeRelay(hostToken, phoneToken).also(relays::add)
        val phoneChannel = loopbackChannel()
        val hostChannel = loopbackChannel()
        val hostHears = Recorder()
        val phoneHears = Recorder()
        QuicLink.serve(hostChannel, relay.address, RelayRoute(relay.address, hostToken), host.certificate, host.pkcs8).also(links::add).start(hostHears)
        val phoneLink = QuicLink.dial(phoneChannel, relay.address, RelayRoute(relay.address, phoneToken), phone.certificate, phone.signer()).also(links::add)
        phoneLink.start(phoneHears)

        assertTrue(phoneHears.awaitEstablished())
        phoneLink.send(frame("through the relay"))

        assertEquals("through the relay", String(hostHears.awaitFrames(1).single().payload))
    }

    @Test
    fun aPhoneThatChangesNetworkMovesToANewSocketAndKeepsItsConnectionAndFrames() {
        val pair = connected()
        assertTrue(pair.phoneHears.awaitEstablished() && pair.hostHears.awaitEstablished())
        // Both ends give each other spare ids once they have looked at what arrived; one frame each way is enough.
        pair.phone.send(frame("before"))
        pair.host.send(frame("hello"))
        assertEquals(1, pair.hostHears.awaitFrames(1).size)
        assertEquals(1, pair.phoneHears.awaitFrames(1).size)

        pair.phone.moveTo(loopbackChannel())
        pair.phone.send(frame("after the move"))

        assertEquals(listOf("before", "after the move"), pair.hostHears.awaitFrames(2).map { String(it.payload) })
        assertFalse("the move did not end the connection", pair.hostHears.isClosed || pair.phoneHears.isClosed)
        pair.host.send(frame("and back"))
        assertEquals("and back", String(pair.phoneHears.awaitFrames(2).last().payload))
    }

    private fun relayed(relay: FakeRelay, hostToken: ByteArray, phoneToken: ByteArray): kotlin.Pair<Recorder, QuicLink> {
        val hostHears = Recorder()
        val hostChannel = loopbackChannel()
        QuicLink.serve(hostChannel, relay.address, RelayRoute(relay.address, hostToken), host.certificate, host.pkcs8).also(links::add).start(hostHears)
        val phoneHears = Recorder()
        val route = RelayRoute(relay.address, phoneToken, relay.streamAddress)
        val phoneLink = QuicLink.dial(loopbackChannel(), relay.address, route, phone.certificate, phone.signer()).also(links::add)
        phoneLink.start(phoneHears)
        assertTrue(phoneHears.awaitEstablished())
        return kotlin.Pair(hostHears, phoneLink)
    }

    @Test
    fun aRelayThatDropsTheirUdpCarriesTheSessionOverItsTcpPort() {
        val hostToken = ByteArray(16) { 0x11 }
        val phoneToken = ByteArray(16) { 0x22 }
        val relay = FakeRelay(hostToken, phoneToken, blocksPhoneUdp = true, answersPings = true).also(relays::add)

        val (hostHears, phoneLink) = relayed(relay, hostToken, phoneToken)
        phoneLink.send(frame("over tcp"))

        assertEquals("over tcp", String(hostHears.awaitFrames(1).single().payload))
        assertEquals(1, relay.tcpConnections)
    }

    @Test
    fun aRelayThatAnswersTheirUdpPingNeverOpensTheTcpPort() {
        val hostToken = ByteArray(16) { 0x11 }
        val phoneToken = ByteArray(16) { 0x22 }
        val relay = FakeRelay(hostToken, phoneToken, answersPings = true).also(relays::add)

        val (hostHears, phoneLink) = relayed(relay, hostToken, phoneToken)
        phoneLink.send(frame("over udp"))

        assertEquals("over udp", String(hostHears.awaitFrames(1).single().payload))
        Thread.sleep(2000)
        assertEquals(0, relay.tcpConnections)
    }

    @Test
    fun aMoveReportsItsNewPathValidatedOnceTheHostHasAnsweredOnIt() {
        val pair = connected()
        assertTrue(pair.phoneHears.awaitEstablished() && pair.hostHears.awaitEstablished())
        pair.phone.send(frame("before"))
        pair.host.send(frame("hello"))
        pair.hostHears.awaitFrames(1)
        pair.phoneHears.awaitFrames(1)

        pair.phone.moveTo(loopbackChannel())
        pair.phone.send(frame("after"))

        assertTrue(pair.phoneHears.awaitPathValidated())
    }

    @Test
    fun theLinkReportsWhatTheConnectionHasMeasuredOnceThereHasBeenTraffic() {
        val pair = connected()
        assertTrue(pair.phoneHears.awaitEstablished())
        pair.host.send(Frame(MessageKind.VideoFrame, ByteArray(30_000)))
        pair.phoneHears.awaitFrames(1)

        val deadline = System.nanoTime() + 5_000_000_000L
        while (pair.host.pathSample() == null && System.nanoTime() < deadline) Thread.onSpinWait()

        val sample = checkNotNull(pair.host.pathSample())
        assertTrue(sample.roundTripNanos > 0)
        assertTrue(sample.minimumRoundTripNanos <= sample.roundTripNanos)
    }

    @Test
    fun anAddressIsWrittenTheWayTheNativeSideParsesIt() {
        assertEquals("127.0.0.1:51515", InetSocketAddress("127.0.0.1", 51515).text())
        assertEquals("[2001:db8:0:0:0:0:0:7]:51515", InetSocketAddress(java.net.InetAddress.getByName("2001:db8::7"), 51515).text())
    }
}
