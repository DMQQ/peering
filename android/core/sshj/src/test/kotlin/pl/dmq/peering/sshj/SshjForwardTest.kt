package pl.dmq.peering.sshj

import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.session.testing.FakeSecretStore
import pl.dmq.peering.ssh.hostkey.HostKeyGate
import pl.dmq.peering.ssh.hostkey.KnownHostsStore
import pl.dmq.peering.ssh.model.SshCredential
import pl.dmq.peering.ssh.model.SshEndpoint
import pl.dmq.peering.ssh.transport.SshConnectRequest
import pl.dmq.peering.ssh.transport.SshFailure
import java.net.InetAddress
import java.net.ServerSocket
import java.net.Socket
import java.nio.file.Files
import java.util.concurrent.LinkedBlockingQueue
import java.util.concurrent.TimeUnit
import kotlin.concurrent.thread

class SshjForwardTest {
    private val root = Files.createTempDirectory("sshj-forward-test")
    private val server = EmbeddedServer(root)
    private val connection = SshjTransport().connect(
        SshConnectRequest(SshEndpoint("127.0.0.1", server.port), "me", SshCredential.Password("pw"), 10_000),
        HostKeyGate(KnownHostsStore(FakeSecretStore()), { 1 }) { true },
    )

    @After
    fun stop() {
        connection.close()
        server.close()
        root.toFile().deleteRecursively()
    }

    @Test
    fun aForwardCarriesBytesToTheFarEndAndBack() {
        val target = ServerSocket(0)
        thread(isDaemon = true) {
            target.accept().use { socket ->
                val byte = socket.getInputStream().read()
                socket.getOutputStream().write(byte + 1)
            }
        }
        val local = ServerSocket(0).use { it.localPort }
        val handle = connection.forward(local, "127.0.0.1", target.localPort) {}
        Socket("127.0.0.1", local).use { client ->
            client.soTimeout = 10_000
            client.getOutputStream().write(41)
            assertEquals(42, client.getInputStream().read())
        }
        handle.close()
        target.close()
    }

    private fun echo(local: Int): Int = Socket("127.0.0.1", local).use { client ->
        client.soTimeout = 10_000
        client.getOutputStream().write(41)
        client.getInputStream().read()
    }

    @Test
    fun aForwardOutlivesAnAddressThatRefusedOneConnection() {
        val remote = ServerSocket(0).use { it.localPort }
        val local = ServerSocket(0).use { it.localPort }
        val refusals = LinkedBlockingQueue<String>()
        val handle = connection.forward(local, "127.0.0.1", remote) { refusals += it }
        // Nothing listens on the far end yet.
        Socket("127.0.0.1", local).close()
        assertNotNull("the refusal is reported", refusals.poll(10, TimeUnit.SECONDS))

        ServerSocket(remote).use { target ->
            thread(isDaemon = true) {
                target.accept().use { it.getOutputStream().write(it.getInputStream().read() + 1) }
            }
            assertEquals(42, echo(local))
        }
        handle.close()
    }

    @Test
    fun stoppingAForwardEndsTheConnectionsItCarries() {
        ServerSocket(0).use { target ->
            val local = ServerSocket(0).use { it.localPort }
            val handle = connection.forward(local, "127.0.0.1", target.localPort) {}
            Socket("127.0.0.1", local).use { client ->
                client.soTimeout = 10_000
                val far = target.accept()
                far.getOutputStream().write(7)
                assertEquals(7, client.getInputStream().read())
                handle.close()
                assertEquals(-1, client.getInputStream().read())
            }
        }
    }

    @Test
    fun aPortAlreadyInUseFailsTheForwardAlone() {
        val busy = ServerSocket(0, 1, InetAddress.getByName("127.0.0.1"))
        val failure = assertThrows(SshFailure.Forward::class.java) { connection.forward(busy.localPort, "127.0.0.1", 1) {} }
        assertTrue(failure.message.orEmpty().contains(busy.localPort.toString()))
        assertTrue(connection.isOpen)
        busy.close()
    }
}
