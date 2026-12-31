package pl.dmq.peering.sshj

import net.schmizz.sshj.SSHClient
import net.schmizz.sshj.connection.Connection
import net.schmizz.sshj.connection.channel.OpenFailException
import net.schmizz.sshj.connection.channel.direct.LocalPortForwarder
import net.schmizz.sshj.connection.channel.direct.Parameters
import pl.dmq.peering.ssh.transport.SshFailure
import pl.dmq.peering.ssh.transport.SshForwardHandle
import java.io.IOException
import java.net.InetAddress
import java.net.InetSocketAddress
import java.net.ServerSocket
import java.net.Socket
import java.util.concurrent.ConcurrentHashMap
import kotlin.concurrent.thread

/**
 * OpenSSH's `-L`. The listener is bound to the loopback address only: 0.0.0.0 would expose the far end to the whole
 * network. The library's own accept loop ends at the first connection the server refuses, and dials one at a time.
 */
internal class SshjForward private constructor(
    private val client: SSHClient,
    private val listener: ServerSocket,
    private val route: Parameters,
    private val onRefused: (reason: String) -> Unit,
) : SshForwardHandle {
    private val carried = ConcurrentHashMap.newKeySet<Socket>()

    private fun listen() {
        while (!listener.isClosed) {
            val socket = try {
                listener.accept()
            } catch (_: IOException) {
                continue
            }
            carried.removeAll { it.isClosed }
            carried += socket
            // One accepted just as the forward stopped would keep carrying traffic.
            if (listener.isClosed) return socket.close()
            thread(name = "ssh-tunnel-${route.localPort}", isDaemon = true) { carry(socket) }
        }
    }

    private fun carry(socket: Socket) {
        try {
            Tunnel(client.connection, socket, route).carry()
        } catch (failure: IOException) {
            socket.runCatching { close() }
            if (!listener.isClosed) onRefused(reasonOf(failure))
        }
    }

    private fun reasonOf(failure: IOException): String =
        generateSequence<Throwable>(failure) { it.cause }.filterIsInstance<OpenFailException>().firstOrNull()?.message?.takeIf { it.isNotBlank() }
            ?: failure.message ?: "The server refused the connection."

    /** Closing a socket ends its copying, and that closes the channel off the caller's thread. */
    override fun close() {
        listener.runCatching { close() }
        carried.forEach { it.runCatching { close() } }
        carried.clear()
    }

    private class Tunnel(connection: Connection, socket: Socket, route: Parameters) :
        LocalPortForwarder.ForwardedChannel(connection, socket, route) {
        fun carry() {
            open()
            start()
        }
    }

    companion object {
        private const val LOOPBACK = "127.0.0.1"

        fun open(client: SSHClient, localPort: Int, remoteHost: String, remotePort: Int, onRefused: (reason: String) -> Unit): SshForwardHandle {
            val socket = ServerSocket()
            try {
                socket.reuseAddress = true
                socket.bind(InetSocketAddress(InetAddress.getByName(LOOPBACK), localPort))
            } catch (failure: IOException) {
                socket.runCatching { close() }
                throw SshFailure.Forward("Port $localPort is already in use on this phone.")
            }
            val forward = SshjForward(client, socket, Parameters(LOOPBACK, localPort, remoteHost, remotePort), onRefused)
            thread(name = "ssh-forward-$localPort", isDaemon = true) { forward.listen() }
            return forward
        }
    }
}
