package pl.dmq.peering.ui.wiring

import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.filter
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.launch
import pl.dmq.peering.feature.files.DownloadCoordinator
import pl.dmq.peering.feature.files.DownloadOutcome
import pl.dmq.peering.feature.files.DownloadSink
import pl.dmq.peering.session.controller.DownloadWriter
import pl.dmq.peering.session.files.FileBrowser
import pl.dmq.peering.session.files.FileTransfer
import java.util.concurrent.ExecutorService
import java.util.concurrent.RejectedExecutionException
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicInteger

/**
 * The bytes of the session's downloads, written in arrival order on one background thread. The coordinator is touched
 * only on that thread; the flags other threads read are state flows.
 */
internal class SessionDownloads : DownloadWriter {
    private val writer: ExecutorService = Executors.newSingleThreadExecutor { task ->
        Thread(task, "peering-downloads").apply { isDaemon = true }
    }
    @Volatile private var closed = false
    private var coordinator: DownloadCoordinator? = null
    private val mutableDestinationFailed = MutableStateFlow(false)
    private val mutableCorrupt = MutableStateFlow(false)
    private val pending = AtomicInteger(0)
    private val caughtUp = Channel<Unit>(Channel.CONFLATED)

    override val backlog: Int get() = pending.get()

    /** True once the chosen destination could not be opened or written; the download it belonged to has ended. */
    val destinationFailed: StateFlow<Boolean> = mutableDestinationFailed.asStateFlow()

    /** True once a finished download did not match the Mac's checksum and was discarded. */
    val corrupt: StateFlow<Boolean> = mutableCorrupt.asStateFlow()

    private val offerFetching = AtomicBoolean(false)

    private val slot = Any()

    /**
     * Reserves the one download slot for a file the computer offered; false when that fetch is already under way or
     * [transferRunning] says another download is. Checked and taken under one lock, before any sink is opened.
     */
    fun claimForOffer(transferRunning: () -> Boolean): Boolean = synchronized(slot) {
        if (offerFetching.get() || transferRunning()) return false
        offerFetching.set(true)
        true
    }

    /** Runs [start] only when no offered file is being fetched and no transfer is running, under the lock the offer's claim takes. */
    fun startIfFree(transferRunning: () -> Boolean, start: () -> Unit): Boolean = synchronized(slot) {
        if (offerFetching.get() || transferRunning()) return false
        start()
        true
    }

    fun releaseOffer() = offerFetching.set(false)

    /** Routes the next download's bytes to [sink]. Call it before the request for the download is sent. */
    fun begin(sink: DownloadSink) {
        mutableDestinationFailed.value = false
        mutableCorrupt.value = false
        submit { coordinator = DownloadCoordinator(sink) }
    }

    /** The user picked no destination, or it could not be opened, so the download does not start. */
    fun refuse() {
        mutableDestinationFailed.value = true
    }

    override fun writeRange(offset: Long, bytes: ByteArray) {
        pending.incrementAndGet()
        val queued = submit {
            try {
                settle { accept(offset, bytes) }
            } finally {
                pending.decrementAndGet()
                caughtUp.trySend(Unit)
            }
        }
        if (!queued) pending.decrementAndGet()
    }

    fun commit(expectedMd5: String? = null) {
        submit { settle { complete(expectedMd5) } }
    }

    /** Commits the finished download and returns once its checksum has been judged, so [corrupt] and [destinationFailed] are final. */
    suspend fun commitAndAwait(expectedMd5: String?) {
        val done = kotlinx.coroutines.CompletableDeferred<Unit>()
        val queued = submit {
            settle { complete(expectedMd5) }
            done.complete(Unit)
        }
        if (queued) done.await()
    }

    fun discard() {
        submit { settle { cancel() } }
    }

    /** Returns once everything queued before the call is written, which a finished transfer's commit is. */
    suspend fun settled() {
        val done = kotlinx.coroutines.CompletableDeferred<Unit>()
        if (!submit { done.complete(Unit) }) return
        done.await()
    }

    /** Ends the writer after the work already queued. */
    fun close() {
        closed = true
        writer.shutdown()
    }

    /**
     * Ends the downloads the browser reports: a finished transfer is committed, a failed one or a destination that
     * failed mid-write is discarded and the Mac's transfer is stopped.
     */
    suspend fun watch(browser: FileBrowser) = coroutineScope {
        launch {
            for (signal in caughtUp) browser.resumeDownload()
        }
        launch {
            destinationFailed.filter { it }.collect {
                browser.cancelDownload()
                discard()
            }
        }
        launch {
            corrupt.filter { it }.collect { browser.reportCorruptDownload() }
        }
        browser.state.map { it.transfer }.distinctUntilChanged().collect { transfer ->
            when (transfer) {
                is FileTransfer.Finished -> commit(transfer.expectedMd5)
                is FileTransfer.Failed -> discard()
                else -> Unit
            }
        }
    }

    /** False when the writer has ended: a late call from another thread has nothing to write to. */
    private fun submit(task: () -> Unit): Boolean {
        if (closed) return false
        return try {
            writer.execute(task)
            true
        } catch (_: RejectedExecutionException) {
            false
        }
    }

    private fun settle(action: DownloadCoordinator.() -> Unit) {
        val current = coordinator ?: return
        try {
            current.action()
        } catch (_: Exception) {
            mutableDestinationFailed.value = true
            coordinator = null
            return
        }
        val outcome = current.outcome ?: return
        if (outcome is DownloadOutcome.Failed) mutableDestinationFailed.value = true
        if (outcome is DownloadOutcome.Corrupt) mutableCorrupt.value = true
        coordinator = null
    }
}
