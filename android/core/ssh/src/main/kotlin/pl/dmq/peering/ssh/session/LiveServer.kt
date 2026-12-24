package pl.dmq.peering.ssh.session

import pl.dmq.peering.session.terminal.TerminalSessions
import pl.dmq.peering.ssh.model.SshCredential
import pl.dmq.peering.ssh.model.SshHost

/**
 * One shell: a connection of its own and its screen. [id] is the shell's, since a server can have several.
 * [credential] is what it signed in with, held only while it lasts so another shell costs no second question.
 */
class LiveServer(val id: String, val session: SshSession, val terminals: TerminalSessions, val credential: SshCredential) {
    val host: SshHost get() = session.host
    val isOver: Boolean get() = session.phase.value is SshPhase.Ended
}

/** What a shell should show once it is up, when it was opened from Files or Ports. */
enum class SshShellPanel { FILES, PORTS }
