package pl.dmq.peering.quic

import java.net.InetSocketAddress
import java.util.concurrent.LinkedBlockingQueue
import java.util.concurrent.TimeUnit
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.session.path.DirectPathMover
import pl.dmq.peering.session.path.PathKind
import pl.dmq.peering.session.path.PathUpdate
import pl.dmq.peering.session.ports.PathDriver
import pl.dmq.peering.session.ports.PathInUse
import pl.dmq.peering.session.ports.PathSockets
import pl.dmq.peering.session.ports.PeerAddress
import pl.dmq.peering.wire.Frame
import pl.dmq.peering.wire.MessageKind

/** A relayed connection moved by the real mover over loopback sockets: onto a second way to the host, and back. */
class QuicDirectPathTest {
    private val hostToken = ByteArray(16) { 1 }
    private val phoneToken = ByteArray(16) { 2 }

    @Test
    fun aRelayedConnectionMovesOntoTheAddressTheRelayNamesAndBackWhenItGoesWithoutReconnecting() {
        val phoneIdentity = TestIdentity("phone")
        val hostIdentity = TestIdentity("host")
        FakeRelay(hostToken, phoneToken).use { relay ->
            val hostChannel = loopbackChannel()
            val host = QuicLink.serve(hostChannel, relay.address, RelayRoute(relay.address, hostToken), hostIdentity.certificate, hostIdentity.pkcs8)
            val phone = QuicLink.dial(loopbackChannel(), relay.address, RelayRoute(relay.address, phoneToken), phoneIdentity.certificate, phoneIdentity.signer())
            DirectDoor(hostChannel.address).use { door ->
                val hostSide = Recorder()
                val phoneSide = Recorder()
                host.start(hostSide)
                phone.start(phoneSide)
                assertTrue("handshake", phoneSide.awaitEstablished() && hostSide.awaitEstablished())

                val updates = LinkedBlockingQueue<PathUpdate>()
                val mover = DirectPathMover(startsOnRelay = true, onTailnet = false, onUpdate = updates::add)
                val watched = Watched(mover)
                phone.drive(watched)
                updates.await(PathUpdate.AskRelay)
                watched.awaitPeer(relay.address)
                phone.run { mover.peerAddressAnswered(PeerAddress(door.address.hostString, door.address.port)) }

                updates.await(PathUpdate.OnPath(PathKind.PUNCHED))
                watched.awaitPeer(door.address)
                val before = door.carried
                phone.send(Frame(MessageKind.Command, "direct".toByteArray()))
                assertEquals("direct", String(hostSide.awaitFrames(1).single().payload))
                assertTrue("the frame went the direct way", door.carried > before)
                repeat(10) {
                    phone.keepAlive()
                    assertEquals("a path that answers is kept", null, updates.poll(200, TimeUnit.MILLISECONDS)?.takeIf { it is PathUpdate.OnPath })
                }

                door.shut = true
                updates.await(PathUpdate.OnPath(PathKind.RELAY))
                phone.send(Frame(MessageKind.Command, "relayed".toByteArray()))
                assertEquals("relayed", String(hostSide.awaitFrames(2).last().payload))
                assertTrue("never reconnected", !phoneSide.isClosed && !hostSide.isClosed)
            }
            phone.close()
            host.close()
        }
    }

    /** The mover, with the path it was last shown noted. */
    private class Watched(private val mover: DirectPathMover) : PathDriver by mover {
        @Volatile private var inUse: PathInUse? = null

        override fun drive(sockets: PathSockets, now: Double): Double {
            inUse = sockets.pathInUse
            return mover.drive(sockets, now)
        }

        fun awaitPeer(expected: InetSocketAddress) {
            val wanted = PeerAddress(expected.hostString, expected.port)
            val deadline = System.nanoTime() + TimeUnit.SECONDS.toNanos(Recorder.PATIENCE)
            while (inUse?.peer != wanted && System.nanoTime() < deadline) Thread.onSpinWait()
            val measured = checkNotNull(inUse)
            assertEquals(wanted, measured.peer)
            assertTrue("measured", measured.roundTripSeconds > 0)
        }
    }

    private fun LinkedBlockingQueue<PathUpdate>.await(wanted: PathUpdate) {
        val seen = mutableListOf<PathUpdate>()
        val deadline = System.nanoTime() + TimeUnit.SECONDS.toNanos(Recorder.PATIENCE)
        while (System.nanoTime() < deadline) {
            val next = poll(100, TimeUnit.MILLISECONDS) ?: continue
            if (next == wanted) return
            seen += next
        }
        throw AssertionError("no $wanted, only $seen")
    }
}
