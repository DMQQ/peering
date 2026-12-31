package pl.dmq.peering.feature.ssh

import android.content.ContentResolver
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch
import pl.dmq.peering.feature.files.FileBrowsingPort
import pl.dmq.peering.session.files.FileBrowser
import pl.dmq.peering.session.files.TransferLimits
import pl.dmq.peering.ssh.session.LiveServer
import pl.dmq.peering.ssh.session.SshPhase
import pl.dmq.peering.ui.wiring.SessionDownloads
import pl.dmq.peering.ui.wiring.SessionFileBrowsing
import kotlin.time.Duration.Companion.seconds

/**
 * The file screens over one server's SFTP: the same browser, downloads and uploads that serve a computer, fed by the
 * server's events instead of a computer's. It has a scope of its own so closing the server ends its watchers.
 */
internal class SshFiles(server: LiveServer, resolver: ContentResolver, parent: CoroutineScope) {
    private val scope = CoroutineScope(parent.coroutineContext + SupervisorJob(parent.coroutineContext[Job]))
    private val downloads = SessionDownloads()
    private val browser = FileBrowser(
        send = server.session::send,
        writeDownloadRange = downloads::writeRange,
        scope = scope,
        listingPatience = 30.seconds,
        downloadBacklog = { downloads.backlog },
        // A file is sent, read back and written over the original, so it crosses the link three times.
        uploadTimeout = { TransferLimits.uploadTimeout(3 * it) },
    )
    private val online = server.session.phase.map { it is SshPhase.Live }
        .stateIn(scope, SharingStarted.Eagerly, server.session.phase.value is SshPhase.Live)

    val port: FileBrowsingPort = SessionFileBrowsing(browser, downloads, resolver, online, scope, deletesToTrash = false)

    init {
        server.session.addListener(browser::onEvent)
        scope.launch { downloads.watch(browser) }
    }

    fun close() {
        scope.cancel()
        downloads.close()
    }
}
