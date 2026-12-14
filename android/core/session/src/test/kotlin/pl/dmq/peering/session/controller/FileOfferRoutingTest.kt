package pl.dmq.peering.session.controller

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.session.connection.LivenessMonitor
import pl.dmq.peering.session.connection.SessionCommands
import pl.dmq.peering.session.ports.Clock
import pl.dmq.peering.session.ports.PeerAddress
import pl.dmq.peering.session.testing.FakeVideoSink
import pl.dmq.peering.session.video.SourceSelection
import pl.dmq.peering.session.video.VideoLanes
import pl.dmq.peering.wire.FileOffer
import pl.dmq.peering.wire.Frame
import pl.dmq.peering.wire.MessageKind
import pl.dmq.peering.wire.ServerHello

class FileOfferRoutingTest {
    private val clock = object : Clock {
        override fun monotonicSeconds() = 0.0

        override fun unixSeconds() = 0L
    }

    private fun router(acceptsFileOffers: Boolean) = FrameRouter(
        liveness = LivenessMonitor(clock),
        commands = SessionCommands(ServerHello(serverID = "s", hostName = "h", protocolVersion = 21, alreadyPaired = true)),
        lanes = VideoLanes(FakeVideoSink(), clock, PeerAddress("relay", 1), ByteArray(16)),
        selection = SourceSelection(),
        agent = null,
        files = null,
        terminals = null,
        acceptsFileOffers = acceptsFileOffers,
    )

    private fun offer(json: String) = Frame(MessageKind.FileOffer, json.toByteArray())

    private val file = """{"id":"3F2504E0-4F89-41D3-9A0C-0305E82C3301","name":"report.pdf","path":"/Users/me/report.pdf","byteCount":2048,"isFolder":false}"""

    @Test
    fun anOfferBecomesAnEventWhenTheHelloAskedForOffers() {
        val events = router(acceptsFileOffers = true).route(offer(file))

        val expected = FileOffer("3F2504E0-4F89-41D3-9A0C-0305E82C3301", "report.pdf", "/Users/me/report.pdf", 2048, false)
        assertEquals(listOf<SessionEvent>(SessionEvent.HostFileOffer(expected)), events)
    }

    @Test
    fun anOfferIsIgnoredWhenTheHelloDidNotAskForOffers() {
        assertTrue(router(acceptsFileOffers = false).route(offer(file)).isEmpty())
    }

    @Test
    fun aFolderOfferHasNoSizeYet() {
        val events = router(true).route(offer("""{"id":"a","name":"Photos","path":"/p","isFolder":true}"""))

        assertNull((events.single() as SessionEvent.HostFileOffer).offer.byteCount)
    }

    @Test
    fun anOfferThatDoesNotParseIsDroppedAndTheSessionGoesOn() {
        assertTrue(router(true).route(offer("""{"name":"missing the id"}""")).isEmpty())
    }
}
