package pl.dmq.peering.feature.files

import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch

/** The video the preview fetched to play, or is fetching. [file] is its local copy once whole. */
data class VideoState(val path: String, val file: String? = null, val isFailed: Boolean = false)

/** Fetches a video whole, to a copy the system's player reads. The preview itself carries only the header. */
internal class InlineVideo(private val port: FileBrowsingPort, private val scope: CoroutineScope) {
    private val current = MutableStateFlow<VideoState?>(null)
    private var fetching: Job? = null

    val state: StateFlow<VideoState?> = current.asStateFlow()

    fun play(path: String) {
        val shown = current.value
        if (shown?.path == path && !shown.isFailed) return
        stop()
        current.value = VideoState(path)
        fetching = scope.launch {
            val file = port.fetchForPlayback(path)
            current.value = VideoState(path, file, isFailed = file == null)
        }
    }

    /** Stops only the fetch for playback, never a download the person asked for. */
    fun stop() {
        val shown = current.value ?: return
        fetching?.cancel()
        port.cancelPlaybackFetch(shown.path)
        current.value = null
    }
}
