package pl.dmq.peering.feature.share

import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlin.coroutines.CoroutineContext

/** What is held for a send: the documents already copied, how many are still being copied, and the ones that could not be. */
internal data class SharedUploadsState(
    val staged: List<StagedShare> = emptyList(),
    val staging: Int = 0,
    val failures: List<StageFailure> = emptyList(),
) {
    /** Documents that are copied or being copied, which the screens count as waiting. */
    val waiting: Int get() = staged.size + staging

    val sources: List<String> get() = staged.map { it.address }

    val isEmpty: Boolean get() = waiting == 0 && failures.isEmpty()
}

/**
 * Documents another app shared, waiting for a computer to be connected and a folder to be chosen. Each is copied into
 * the app's cache at once on [copying], so the sender's read grant need not last, and the copies are removed once sent,
 * on [discard], and by [SharedStaging.sweep] at launch if the process dies first.
 */
internal class SharedUploads(
    private val staging: SharedStaging,
    private val scope: CoroutineScope,
    private val copying: CoroutineContext,
) {
    private val held = MutableStateFlow(SharedUploadsState())
    private val turn = Mutex()
    private val jobs = mutableListOf<Job>()
    private val received = mutableSetOf<String>()

    val state: StateFlow<SharedUploadsState> = held.asStateFlow()

    /** Starts copying [addresses] behind what is already held, so a second share before the first is sent does not lose it. Called from the main thread. */
    fun receive(addresses: List<String>) {
        val fresh = addresses.filter { received.add(it) }.take((SharedFiles.LIMIT - held.value.waiting).coerceAtLeast(0)).ifEmpty { return }
        held.update { it.copy(staging = it.staging + fresh.size) }
        jobs += scope.launch(copying) {
            val result = turn.withLock { staging.stage(fresh, held.value.staged.sumOf { it.bytes }) }
            if (!isActive) {
                staging.delete(result.staged)
                return@launch
            }
            held.update {
                it.copy(staged = it.staged + result.staged, staging = it.staging - fresh.size, failures = it.failures + result.failures)
            }
        }
    }

    /** Removes the copies at [sent] addresses once they are sent. They stay listed so the screen can say it is done. */
    fun deleteFiles(sent: List<String>) {
        val shares = held.value.staged.filter { it.address in sent }
        scope.launch(copying) { staging.delete(shares) }
    }

    /** Drops everything: copying stops, copies are removed and the person is no longer asked about them. */
    fun discard() {
        val shares = held.value.staged
        jobs.forEach { it.cancel() }
        jobs.clear()
        received.clear()
        held.value = SharedUploadsState()
        scope.launch(copying) { staging.delete(shares) }
    }

    fun dismissFailures() {
        held.update { it.copy(failures = emptyList()) }
    }

    fun sweep(nowMillis: Long) = staging.sweep(nowMillis, SWEEP_AGE_MILLIS)

    private companion object {
        const val SWEEP_AGE_MILLIS = 24 * 60 * 60 * 1000L
    }
}
