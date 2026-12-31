package pl.dmq.peering.quic

import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.wire.Frame
import pl.dmq.peering.wire.MessageKind

/** The size of frame a host may make the phone buffer over QUIC, before and after it has proved itself. */
class QuicFrameLimitTest {
    private val host = TestIdentity("host")
    private val phone = TestIdentity("phone")
    private val phoneHears = Recorder()
    private val links = mutableListOf<QuicLink>()
    private val hello = Frame(MessageKind.ServerHello, "{}".toByteArray())
    private val catalogue = Frame(MessageKind.Catalog, ByteArray(1_500_000) { (it % 251).toByte() })

    @After
    fun tearDown() = links.forEach { it.close("test over") }

    /** A host link to a phone that calls the host proven at a frame [proves] accepts. */
    private fun hostOf(proves: (Frame) -> Boolean): QuicLink {
        val phoneChannel = loopbackChannel()
        val hostChannel = loopbackChannel()
        val hostHears = Recorder()
        val hostLink = QuicLink.serve(hostChannel, phoneChannel.address, null, host.certificate, host.pkcs8).also(links::add)
        hostLink.start(hostHears)
        val phoneLink = QuicLink.dial(phoneChannel, hostChannel.address, null, phone.certificate, phone.signer()).also(links::add)
        phoneHears.onEachFrame = { phoneLink.frameJudged(proves(it)) }
        phoneLink.start(phoneHears)
        assertTrue(phoneHears.awaitEstablished() && hostHears.awaitEstablished())
        return hostLink
    }

    @Test
    fun aHostThatHasProvedNothingCannotHaveThePhoneBufferAFrameOverTheLimit() {
        val hostLink = hostOf { false }

        hostLink.send(Frame(MessageKind.Catalog, ByteArray(64 * 1024)))

        assertTrue(phoneHears.awaitClosed())
        assertEquals(emptyList<Frame>(), phoneHears.frames.toList())
    }

    @Test
    fun smallFramesOfAnUnprovenHostKeepComingOneAfterAnother() {
        val hostLink = hostOf { false }
        val sent = (1..20).map { Frame(MessageKind.Notice, "$it".toByteArray()) }

        sent.forEach(hostLink::send)

        assertEquals(sent, phoneHears.awaitFrames(20))
    }

    @Test
    fun largeFramesRightBehindTheOneThatProvesTheHostArriveWhole() {
        val hostLink = hostOf { it.kind == MessageKind.ServerHello }

        listOf(hello, catalogue, catalogue).forEach(hostLink::send)

        assertEquals(listOf(hello, catalogue, catalogue), phoneHears.awaitFrames(3))
        assertFalse(phoneHears.isClosed)
    }

    @Test
    fun aLargePictureIsPutTogetherOnlyForAProvenHost() {
        val picture = Frame(MessageKind.VideoFrame, ByteArray(100_000) { (it % 241).toByte() })
        val hostLink = hostOf { it.kind == MessageKind.ServerHello }
        hostLink.send(hello)
        phoneHears.awaitFrames(1)

        hostLink.send(picture)

        assertEquals(picture, phoneHears.awaitFrames(2).last())
    }
}
