package pl.dmq.peering.session.controller

import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import pl.dmq.peering.session.agent.AgentChat
import pl.dmq.peering.session.agent.guard.AgentGuard
import pl.dmq.peering.session.files.FileBrowser
import pl.dmq.peering.session.preview.PreviewProxyClient
import pl.dmq.peering.session.terminal.TerminalSessions
import pl.dmq.peering.wire.AgentRequest
import pl.dmq.peering.wire.Frame
import pl.dmq.peering.wire.MessageKind
import pl.dmq.peering.wire.ServerHello
import kotlin.time.Duration.Companion.seconds

/**
 * The agent chat and the file browser of one phone. Each is created on the first link, and it outlives the links
 * it is used on: its requests go out on whichever link is current, and a request made while the link is down is dropped.
 */
internal class SessionServices(private val ports: SessionPorts, private val currentLink: () -> ConnectedLink?) {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)

    var agentChat: AgentChat? = null
        private set

    var fileBrowser: FileBrowser? = null
        private set

    var terminals: TerminalSessions? = null
        private set

    /** Pages from the computer's loopback for the web preview; exists where agent chats do, since that is where the preview is offered. */
    var preview: PreviewProxyClient? = null
        private set

    fun attach(hello: ServerHello) {
        if (terminals == null) {
            terminals = TerminalSessions(
                send = { request ->
                    currentLink()?.enqueue(Frame(MessageKind.TerminalRequest, request.toJson().toByteArray(Charsets.UTF_8)))
                },
                scope = scope,
            )
        }
        if (agentChat == null) agentChat = newAgentChat()
        agentChat?.guard?.attach(hello.serverID)
        if (preview == null) {
            preview = PreviewProxyClient(transmit = { command ->
                currentLink()?.enqueue(Frame(MessageKind.PreviewRequest, command.toJson().toByteArray(Charsets.UTF_8))) != null
            })
        }
        if (fileBrowser == null) {
            fileBrowser = FileBrowser(
                send = { request ->
                    currentLink()?.enqueue(Frame(MessageKind.TerminalRequest, request.toJson().toByteArray(Charsets.UTF_8)))
                },
                writeDownloadRange = ports.downloads::writeRange,
                scope = scope,
                listingPatience = LISTING_PATIENCE,
                downloadBacklog = { ports.downloads.backlog },
            )
        }
    }

    private fun newAgentChat(): AgentChat {
        val send = { request: AgentRequest ->
            currentLink()?.enqueue(Frame(MessageKind.AgentRequest, request.toJson().toByteArray(Charsets.UTF_8)))
            Unit
        }
        return AgentChat(ports.agentDecisionsOnly, ports.agentStore?.let { AgentGuard(it, send) }, send)
    }

    private companion object {
        /** Longer than the computer's own 15 seconds, so its answer about a drive that hangs arrives first. */
        val LISTING_PATIENCE = 20.seconds
    }
}
