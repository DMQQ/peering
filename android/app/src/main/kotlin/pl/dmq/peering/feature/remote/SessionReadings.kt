package pl.dmq.peering.feature.remote

import android.os.SystemClock
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.graphics.ImageBitmap
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext
import pl.dmq.peering.feature.stage.LocalMacWallpapers
import pl.dmq.peering.session.screen.VideoRate
import pl.dmq.peering.session.screen.VideoRateMeter

private const val SAMPLE_MILLIS = 1_000L

/** What the top bar reads from outside the session's published state. */
internal data class SessionReadings(val rate: VideoRate = VideoRate(), val wallpaper: ImageBitmap? = null)

@Composable
internal fun rememberSessionReadings(model: RemoteModel): SessionReadings {
    var rate by remember(model) { mutableStateOf(VideoRate()) }
    LaunchedEffect(model) {
        val meter = VideoRateMeter()
        while (true) {
            model.videoCounters?.let { rate = meter.sample(it, SystemClock.elapsedRealtime() / 1000.0) }
            delay(SAMPLE_MILLIS)
        }
    }
    val wallpapers = LocalMacWallpapers.current
    val wallpaper by produceState<ImageBitmap?>(null, model.hostId) {
        value = model.hostId?.let { withContext(Dispatchers.IO) { wallpapers.cached(it) } }
    }
    return SessionReadings(rate, wallpaper)
}
