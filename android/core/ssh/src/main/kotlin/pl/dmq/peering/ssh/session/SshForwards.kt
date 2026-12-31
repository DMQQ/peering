package pl.dmq.peering.ssh.session

import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import pl.dmq.peering.ssh.model.SshPortForward
import pl.dmq.peering.ssh.transport.SshConnection
import pl.dmq.peering.ssh.transport.SshForwardHandle

sealed interface ForwardStatus {
    data object Stopped : ForwardStatus

    /** [problem] is the last connection the server refused, which does not take the tunnel down: the next may succeed. */
    data class Running(val problem: String?) : ForwardStatus

    /** [reason] names what went wrong for this tunnel alone: a refused channel says nothing about the shell, which stays usable. */
    data class Failed(val reason: String) : ForwardStatus
}

/**
 * The tunnels of one server and whether each is up. Shared by its shells: one connection carries them, and they move
 * to another shell's when that one ends. Intent (which are enabled) lives on the saved server.
 */
class SshForwards {
    private class Tunnel(val forward: SshPortForward, val handle: SshForwardHandle)

    private val running = LinkedHashMap<String, Tunnel>()
    private val links = ArrayList<SshConnection>()
    private val mutableStatus = MutableStateFlow<Map<String, ForwardStatus>>(emptyMap())

    val status: StateFlow<Map<String, ForwardStatus>> = mutableStatus.asStateFlow()

    @Synchronized
    fun attach(link: SshConnection) {
        links += link
    }

    @Synchronized
    fun detach(link: SshConnection) {
        val carried = links.firstOrNull() === link
        links.remove(link)
        if (!carried) return
        val moved = running.values.map { it.forward }
        closeAll()
        if (links.isNotEmpty()) moved.forEach(::start)
    }

    @Synchronized
    fun start(forward: SshPortForward) {
        val link = links.firstOrNull() ?: return
        if (forward.id in running) return
        try {
            val handle = link.forward(forward.localPort, forward.remoteHost, forward.remotePort) { note(forward.id, it) }
            running[forward.id] = Tunnel(forward, handle)
            mutableStatus.update { it + (forward.id to ForwardStatus.Running(problem = null)) }
        } catch (failure: Exception) {
            val reason = failure.message ?: "The tunnel could not be opened."
            mutableStatus.update { it + (forward.id to ForwardStatus.Failed(reason)) }
        }
    }

    @Synchronized
    fun stop(id: String) {
        running.remove(id)?.handle?.runCatching { close() }
        mutableStatus.update { it + (id to ForwardStatus.Stopped) }
    }

    @Synchronized
    private fun note(id: String, problem: String) {
        if (id in running) mutableStatus.update { it + (id to ForwardStatus.Running(problem)) }
    }

    private fun closeAll() {
        running.values.forEach { it.handle.runCatching { close() } }
        running.clear()
        mutableStatus.update { current -> current.mapValues { ForwardStatus.Stopped } }
    }
}
