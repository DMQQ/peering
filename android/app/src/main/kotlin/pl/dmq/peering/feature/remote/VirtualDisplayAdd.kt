package pl.dmq.peering.feature.remote

import android.content.res.Configuration
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalConfiguration
import kotlinx.coroutines.delay

/** An add in flight, shared by the banner that asks for the first display and the tile that asks for more. */
internal class VirtualDisplayAdd(val busy: Boolean, val start: () -> Unit)

/** The computer answers only by its list growing, so the wait ends then, or after [VIRTUAL_DISPLAY_PENDING_MILLIS]. */
@Composable
internal fun rememberVirtualDisplayAdd(count: Int, presenter: SourcesPresenter): VirtualDisplayAdd {
    var adding by remember { mutableStateOf(false) }
    val landscape = LocalConfiguration.current.orientation == Configuration.ORIENTATION_LANDSCAPE
    LaunchedEffect(count) { adding = false }
    LaunchedEffect(adding) {
        if (adding) {
            delay(VIRTUAL_DISPLAY_PENDING_MILLIS)
            adding = false
        }
    }
    return VirtualDisplayAdd(adding) {
        adding = true
        presenter.addVirtualDisplay(landscape)
    }
}

/** Longer than the host's retries to confirm a display, so an honest failure gives the spinner up and a success clears it sooner. */
internal const val VIRTUAL_DISPLAY_PENDING_MILLIS = 7_000L
