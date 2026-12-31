package pl.dmq.peering.quic

import java.io.IOException
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.toList
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.wire.Frame
import pl.dmq.peering.wire.FrameDecoder
import pl.dmq.peering.wire.FrameEncoder
import pl.dmq.peering.wire.MessageKind

class QuicControlTransportTest {
    private val host = TestIdentity("host")
    private val phone = TestIdentity("phone")
    private val closing = mutableListOf<AutoCloseable>()

    @After
    fun tearDown() {
        closing.forEach(AutoCloseable::close)
    }

    private class Open(val transport: QuicControlTransport, val hostLink: QuicLink, val hostHears: Recorder)

    private fun open(signer: KeystoreSigner = phone.signer(), hostIdentity: TestIdentity = host, mover: (() -> java.nio.channels.DatagramChannel)? = null): Open = runBlocking {
        val phoneChannel = loopbackChannel()
        val hostChannel = loopbackChannel()
        val hostHears = Recorder()
        val hostLink = QuicLink.serve(hostChannel, phoneChannel.address, null, hostIdentity.certificate, hostIdentity.pkcs8)
        hostLink.start(hostHears)
        val link = QuicLink.dial(phoneChannel, hostChannel.address, null, phone.certificate, signer)
        val transport = QuicControlTransport.open(link, 10_000, mover)
        closing += AutoCloseable { transport.close(); hostLink.close() }
        Open(transport, hostLink, hostHears)
    }

    @Test
    fun theHostsPinIsTheSixtyFiveBytePointInItsCertificate() {
        val opened = open()

        val pin = checkNotNull(opened.transport.peerPublicKey())

        assertEquals(65, pin.size)
        assertEquals(0x04, pin[0].toInt())
        assertArrayEquals(PublicKeys.pointOf(host.certificate), pin)
    }

    @Test
    fun framedBytesWrittenToTheTransportReachTheHostAsFramesOnTheirOwnStreams() = runBlocking<Unit> {
        val opened = open()
        val bytes = FrameEncoder.encode(MessageKind.ClientHello, "hello".toByteArray()) + FrameEncoder.encode(MessageKind.Command, "{}".toByteArray())
        // The second frame is cut in two, as a socket's write might.
        opened.transport.send(bytes.copyOfRange(0, bytes.size - 1))
        opened.transport.send(bytes.copyOfRange(bytes.size - 1, bytes.size))

        val frames = opened.hostHears.awaitFrames(2)

        assertEquals(listOf(MessageKind.ClientHello, MessageKind.Command), frames.map { it.kind })
    }

    @Test
    fun framesTheHostSendsComeOutOfTheTransportFramedAgainForTheSessionsDecoder() = runBlocking<Unit> {
        val opened = open()
        opened.hostLink.send(Frame(MessageKind.Catalog, "catalogue".toByteArray()))

        val chunk = opened.transport.received.first()

        val decoder = FrameDecoder().apply { push(chunk) }
        assertEquals(Frame(MessageKind.Catalog, "catalogue".toByteArray()), decoder.next())
    }

    @Test
    fun theFrameBehindTheOneThatProvesTheHostComesOnceTheSessionHasSaidSo() = runBlocking<Unit> {
        val opened = open()
        val catalogue = Frame(MessageKind.Catalog, ByteArray(300_000) { (it % 251).toByte() })
        opened.hostLink.send(Frame(MessageKind.ServerHello, "{}".toByteArray()))
        opened.hostLink.send(catalogue)
        opened.transport.received.first()

        opened.transport.frameJudged(provesHost = true)

        val decoder = FrameDecoder().apply { push(opened.transport.received.first()) }
        assertEquals(catalogue, decoder.next())
    }

    @Test
    fun aPictureArrivesWholeThroughTheTransportToo() = runBlocking<Unit> {
        val opened = open()
        val picture = Frame(MessageKind.VideoFrame, ByteArray(50_000) { (it % 241).toByte() })
        opened.hostLink.send(picture)

        val decoder = FrameDecoder().apply { push(opened.transport.received.first()) }

        assertEquals(picture, decoder.next())
    }

    @Test
    fun closingTheTransportEndsTheStreamOfReceivedBytesAndRefusesFurtherWrites() = runBlocking<Unit> {
        val opened = open()
        opened.transport.close()

        assertTrue(opened.hostHears.awaitClosed())
        assertEquals(emptyList<ByteArray>(), opened.transport.received.toList())
        assertThrows(IOException::class.java) { runBlocking { opened.transport.send(FrameEncoder.encode(MessageKind.Ping, ByteArray(0))) } }
    }

    @Test
    fun itIsQuicSoTheSessionOpensNoSecondConnectionBesideIt() {
        assertTrue(open().transport.isQuic)
    }

    @Test
    fun closingTheTransportFirstTellsTheHostThePhoneIsLeaving() {
        val opened = open()

        opened.transport.close()

        assertTrue(opened.hostHears.awaitClosed())
        assertEquals(listOf(MessageKind.Goodbye), opened.hostHears.frames.map { it.kind })
        assertEquals("closed", opened.hostHears.closedReason)
    }

    @Test
    fun closingTwiceSaysGoodbyeOnce() {
        val opened = open()

        opened.transport.close()
        opened.transport.close()

        assertTrue(opened.hostHears.awaitClosed())
        assertEquals(1, opened.hostHears.frames.count { it.kind == MessageKind.Goodbye })
    }

    @Test
    fun followingTheNetworkMovesTheConnectionToASocketOnTheNewOneAndTheSessionCarriesOn() {
        var sockets = 0
        val opened = open(mover = { sockets += 1; loopbackChannel() })
        runBlocking {
            opened.transport.send(FrameEncoder.encode(MessageKind.Ping, "1".toByteArray()))
            opened.hostLink.send(Frame(MessageKind.Pong, "1".toByteArray()))
            opened.transport.received.first()
        }

        assertTrue(opened.transport.followNetwork())
        runBlocking { opened.transport.send(FrameEncoder.encode(MessageKind.Ping, "2".toByteArray())) }

        assertEquals(listOf("1", "2"), opened.hostHears.awaitFrames(2).map { String(it.payload) })
        assertEquals(1, sockets)
        assertTrue(!opened.hostHears.isClosed)
    }

    @Test
    fun aTransportGivenNoWayToOpenASocketSaysItCannotFollow() {
        assertTrue(!open().transport.followNetwork())
    }

    @Test
    fun aSocketThatCannotBeOpenedOnTheNewNetworkIsNotAFailureOfTheSession() {
        val opened = open(mover = { throw java.io.IOException("no network") })

        assertTrue(!opened.transport.followNetwork())
        assertTrue(!opened.hostHears.isClosed)
    }

    @Test
    fun aKeystoreThatFailsLeavesNoTransportAndATimelyException() {
        assertThrows(IOException::class.java) { open(signer = KeystoreSigner { null }) }
    }

    @Test
    fun aHostThatNeverAnswersIsGivenUpOnAtTheTimeout() {
        val silent = loopbackChannel().also { closing += AutoCloseable { it.close() } }
        val link = QuicLink.dial(loopbackChannel(), silent.address, null, phone.certificate, phone.signer())

        val failure = assertThrows(IOException::class.java) { runBlocking { QuicControlTransport.open(link, 300) } }

        assertTrue(failure.message.orEmpty().isNotEmpty())
    }

    @Test
    fun theLinksMeasurementsAreAvailableThroughTheTransport() {
        val opened = open()
        opened.hostLink.send(Frame(MessageKind.VideoFrame, ByteArray(20_000)))
        runBlocking { opened.transport.received.first() }
        val deadline = System.nanoTime() + 5_000_000_000L
        while (opened.transport.pathSample() == null && System.nanoTime() < deadline) Thread.onSpinWait()

        assertTrue(checkNotNull(opened.transport.pathSample()).roundTripNanos > 0)
    }
}
