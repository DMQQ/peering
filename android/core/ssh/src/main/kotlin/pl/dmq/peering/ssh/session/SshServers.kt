package pl.dmq.peering.ssh.session

import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import pl.dmq.peering.session.terminal.TerminalSessions
import pl.dmq.peering.ssh.hostkey.HostKeyGate
import pl.dmq.peering.ssh.hostkey.HostKeyPrompter
import pl.dmq.peering.ssh.hostkey.KnownHostsStore
import pl.dmq.peering.ssh.model.SshCredential
import pl.dmq.peering.ssh.model.SshHost
import pl.dmq.peering.ssh.model.SshHostLock
import pl.dmq.peering.ssh.model.SshPortForward
import pl.dmq.peering.ssh.model.SshScreenTail
import pl.dmq.peering.ssh.store.SshCredentialStore
import pl.dmq.peering.ssh.store.SshHostStore
import pl.dmq.peering.ssh.store.SshPasscodeStore
import pl.dmq.peering.ssh.store.SshPreviewStore
import pl.dmq.peering.ssh.transport.SshRecovery
import pl.dmq.peering.ssh.transport.SshTransport

/** What stands between a tap and the shell. Only one is asked at a time. */
sealed interface OpenGate {
    /** [failures] counts wrong passcodes, so the sheet can say so and clear itself for each new attempt. */
    data class Locked(val host: SshHost, val failures: Int = 0) : OpenGate

    data class NeedsPassword(val host: SshHost) : OpenGate
}

/**
 * The Servers tab's brain: the saved servers, the open connections, and the order of questions before one opens
 * (the lock, then a password if none is saved). A lock is checked here, on the one way in, because a check on a row's
 * tap is walked past by every other entrance.
 */
class SshServers(
    private val hostStore: SshHostStore,
    private val credentials: SshCredentialStore,
    private val passcodes: SshPasscodeStore,
    private val knownHosts: KnownHostsStore,
    private val previewStore: SshPreviewStore,
    private val transport: SshTransport,
    private val scope: CoroutineScope,
    private val io: CoroutineDispatcher,
    private val nowMillis: () -> Long,
    private val newId: () -> String,
) {
    val prompter = HostKeyPrompter()
    private val forwards = HashMap<String, SshForwards>()
    private val mutablePreviews = MutableStateFlow(previewStore.all())
    private val mutablePendingPanel = MutableStateFlow<SshShellPanel?>(null)

    /** Each server's last lines, by host id. */
    val previews: StateFlow<Map<String, List<String>>> = mutablePreviews.asStateFlow()
    val pendingPanel: StateFlow<SshShellPanel?> = mutablePendingPanel.asStateFlow()

    private val mutableHosts = MutableStateFlow(SshHostStore.ordered(hostStore.load().orEmpty()))

    /** Changes shown but not stored yet, oldest first: the list could not be read or written when they were made. */
    private val unsaved = mutableListOf<(List<SshHost>) -> List<SshHost>>()
    private val mutableLive = MutableStateFlow<List<LiveServer>>(emptyList())
    private val mutableSelected = MutableStateFlow<String?>(null)
    private val mutableGate = MutableStateFlow<OpenGate?>(null)

    val hosts: StateFlow<List<SshHost>> = mutableHosts.asStateFlow()
    val live: StateFlow<List<LiveServer>> = mutableLive.asStateFlow()

    /** The id of the shell on screen, or null for the list. */
    val selected: StateFlow<String?> = mutableSelected.asStateFlow()
    val gate: StateFlow<OpenGate?> = mutableGate.asStateFlow()

    fun newHostId(): String = newId()

    /** Saves [host], and its passcode when it is locked by one. A passcode that could not be stored leaves the server unlocked, visibly, rather than locked with no way in. */
    fun save(host: SshHost, passcode: String? = null) {
        var accepted = host
        if (host.lock == SshHostLock.PASSCODE) {
            val stored = if (passcode != null) {
                passcodes.set(passcode, host.id)
            } else {
                passcodes.presence(host.id) != SshPasscodeStore.Presence.ABSENT
            }
            if (!stored) accepted = host.copy(lock = SshHostLock.OFF)
        } else {
            passcodes.remove(host.id)
        }
        persist { list -> if (list.any { it.id == accepted.id }) list.map { if (it.id == accepted.id) accepted else it } else list + accepted }
    }

    /** Whether the credential was kept. A null [credential] leaves what is saved as it is. */
    fun apply(credential: SshCredential?, host: SshHost, remember: Boolean): Boolean {
        if (credential == null) return true
        return if (remember || credential is SshCredential.Key) credentials.save(credential, host.id) else credentials.remove(host.id)
    }

    /** A shell still running on a deleted server stays up, and stays listed until it is left. */
    fun delete(host: SshHost) {
        credentials.remove(host.id)
        passcodes.remove(host.id)
        knownHosts.forget(host.endpoint)
        forgetPreview(host.id)
        persist { list -> list.filterNot { it.id == host.id } }
    }

    fun storedCredential(host: SshHost): SshCredential? = credentials.credential(host.id)

    fun hasStoredCredential(host: SshHost): Boolean = credentials.hasCredential(host.id)

    fun hasPasscode(host: SshHost): Boolean = passcodes.hasPasscode(host.id)

    fun forgetCredential(host: SshHost) {
        credentials.remove(host.id)
    }

    fun isKeyKnown(host: SshHost): Boolean = knownHosts.host(host.endpoint) != null

    /** The only route past a changed key, so it is a deliberate act on the server's own row. */
    fun forgetKey(host: SshHost) {
        knownHosts.forget(host.endpoint)
    }

    /** The server's running shells, oldest first. */
    fun shells(hostId: String): List<LiveServer> = mutableLive.value.filter { it.host.id == hostId && !it.isOver }

    fun forwardStatus(hostId: String): StateFlow<Map<String, ForwardStatus>> = forwards(hostId).status

    fun startForward(hostId: String, forward: SshPortForward) {
        scope.launch(io) { forwards(hostId).start(forward) }
    }

    fun stopForward(hostId: String, id: String) {
        scope.launch(io) { forwards(hostId).stop(id) }
    }

    /** The one door: a running shell is returned to, a locked server asks first. [panel] is what to show once it is up. */
    fun requestOpen(host: SshHost, panel: SshShellPanel? = null) {
        mutablePendingPanel.value = panel
        shells(host.id).firstOrNull()?.let { return select(it.id) }
        if (host.lock.isLocked) mutableGate.value = OpenGate.Locked(host) else proceed(host)
    }

    fun takePendingPanel(): SshShellPanel? = mutablePendingPanel.value.also { mutablePendingPanel.value = null }

    /** A second shell on a machine already in view, so not through its lock. */
    fun openAnother(host: SshHost) {
        val credential = credentials.credential(host.id) ?: shells(host.id).lastOrNull()?.credential
        if (credential == null) mutableGate.value = OpenGate.NeedsPassword(host) else connect(host, credential)
    }

    fun recover(shellId: String, recovery: SshRecovery) {
        val shell = mutableLive.value.firstOrNull { it.id == shellId } ?: return
        val host = mutableHosts.value.firstOrNull { it.id == shell.host.id } ?: shell.host
        when (recovery) {
            SshRecovery.RETRY -> retry(shell, host)
            SshRecovery.ASK_PASSWORD -> {
                close(shellId)
                mutableGate.value = OpenGate.NeedsPassword(host)
            }
            SshRecovery.FORGET_KEY -> {
                forgetKey(host)
                retry(shell, host)
            }
            SshRecovery.EDIT -> Unit
        }
    }

    private fun retry(shell: LiveServer, host: SshHost) {
        close(shell.id)
        connect(host, credentials.credential(host.id) ?: shell.credential)
    }

    /** Called once the device's own unlock (biometrics or its fallback) has been satisfied. */
    fun unlockedByDevice(host: SshHost) = accept(host)

    fun submitPasscode(code: String, host: SshHost) {
        if (!SshPasscodeStore.isValid(code)) return
        if (passcodes.verify(code, host.id)) return accept(host)
        val before = (mutableGate.value as? OpenGate.Locked)?.failures ?: 0
        mutableGate.value = OpenGate.Locked(host, before + 1)
    }

    fun submitPassword(password: String, remember: Boolean, host: SshHost) {
        mutableGate.value = null
        val credential = SshCredential.Password(password)
        if (remember) credentials.save(credential, host.id)
        connect(host, credential)
    }

    fun cancelGate() {
        mutableGate.value = null
    }

    fun select(id: String?) {
        mutableSelected.value = id
    }

    /** Ends the shell, answers its pending host-key questions with no, and removes it. */
    fun close(id: String) {
        val server = mutableLive.value.firstOrNull { it.id == id } ?: return
        savePreview(id)
        prompter.refuse(id)
        server.session.close()
        mutableLive.update { list -> list.filterNot { it.id == id } }
        if (mutableSelected.value == id) mutableSelected.value = mutableLive.value.lastOrNull()?.id
    }

    /** Back to the list: running shells stay up, ended ones are not worth returning to. */
    fun leave() {
        mutableLive.value.forEach { savePreview(it.id) }
        mutableLive.update { list -> list.filterNot { it.isOver } }
        mutableSelected.value = null
    }

    /** Kept on the phone in the open, so never for a server behind a lock. */
    fun savePreview(shellId: String) {
        val shell = mutableLive.value.firstOrNull { it.id == shellId } ?: return
        val host = mutableHosts.value.firstOrNull { it.id == shell.host.id } ?: shell.host
        if (host.lock.isLocked) return forgetPreview(host.id)
        val tab = shell.terminals.state.value.tabs.firstOrNull() ?: return
        val lines = SshScreenTail.lines(shell.terminals.snapshot(tab.id).lines.map { it.text })
        if (lines.isEmpty()) return
        previewStore.save(lines, host.id)
        mutablePreviews.value = previewStore.all()
    }

    fun closeAll() {
        prompter.refuseAll()
        mutableLive.value.forEach { it.session.close() }
        mutableLive.value = emptyList()
        mutableSelected.value = null
    }

    private fun forgetPreview(hostId: String) {
        previewStore.remove(hostId)
        mutablePreviews.value = previewStore.all()
    }

    private fun forwards(hostId: String): SshForwards = synchronized(forwards) { forwards.getOrPut(hostId) { SshForwards() } }

    private fun accept(host: SshHost) {
        mutableGate.value = null
        proceed(host)
    }

    private fun proceed(host: SshHost) {
        val credential = credentials.credential(host.id)
        if (credential == null) mutableGate.value = OpenGate.NeedsPassword(host) else connect(host, credential)
    }

    private fun connect(host: SshHost, credential: SshCredential) {
        val id = newId()
        val gate = HostKeyGate(knownHosts, nowMillis) { prompt -> prompter.ask(prompt, id) }
        val session = SshSession(host, credential, transport, gate, scope, io, forwards(host.id))
        val terminals = TerminalSessions(send = session::send, scope = scope, firstSizeReplaces = true)
        session.addListener(terminals::onEvent)
        mutableLive.update { it + LiveServer(id, session, terminals, credential) }
        mutableSelected.value = id
        session.connect()
        scope.launch {
            if (session.phase.first { it !is SshPhase.Connecting } is SshPhase.Live) markConnected(host.id)
        }
    }

    private fun markConnected(id: String) {
        persist { list -> list.map { if (it.id == id) it.copy(lastConnectedAt = nowMillis()) else it } }
    }

    /** Reads again what could not be read when the app started, and stores the changes that were waiting for it. */
    @Synchronized
    fun reload() {
        val stored = if (unsaved.isEmpty()) {
            hostStore.load()
        } else {
            hostStore.update { list -> unsaved.fold(list) { edited, change -> change(edited) } }
        } ?: return
        unsaved.clear()
        mutableHosts.value = SshHostStore.ordered(stored)
        mutablePreviews.value = previewStore.all()
    }

    /** Applied to the stored list rather than the one on screen, which is empty after a read that failed at start. */
    @Synchronized
    private fun persist(change: (List<SshHost>) -> List<SshHost>) {
        unsaved += change
        mutableHosts.update { SshHostStore.ordered(change(it)) }
        reload()
    }
}
