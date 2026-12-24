package pl.dmq.peering.feature.remote

import android.content.pm.ActivityInfo
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.StayCurrentLandscape
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.delay
import pl.dmq.peering.R
import pl.dmq.peering.ui.kit.Motion
import pl.dmq.peering.ui.kit.sessionSurface
import pl.dmq.peering.ui.kit.tappable
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.PillShape
import pl.dmq.peering.ui.theme.peeringShapes
import pl.dmq.peering.ui.wiring.findActivity

private const val SHOWN_MILLIS = 3_000L

/** Says once that side-on gives the picture the whole display. Asking to rotate works with auto-rotate off too. */
@Composable
internal fun LandscapeHint(visible: Boolean, onDismiss: () -> Unit) {
    val activity = LocalContext.current.findActivity()
    // The request is let go when the session screen leaves, or the whole app would stay sideways.
    DisposableEffect(activity) {
        onDispose {
            if (activity?.isChangingConfigurations == false) activity.requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_UNSPECIFIED
        }
    }
    LaunchedEffect(visible) {
        if (visible) {
            delay(SHOWN_MILLIS)
            onDismiss()
        }
    }
    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
        AnimatedVisibility(visible, enter = Motion.enter, exit = Motion.leave) {
            Column(
                Modifier.widthIn(max = 290.dp).sessionSurface(peeringShapes.large).tappable(onDismiss).padding(22.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(14.dp),
            ) {
                Icon(Icons.Outlined.StayCurrentLandscape, contentDescription = null, tint = PeeringColors.ink, modifier = Modifier.size(36.dp))
                Text(stringResource(R.string.session_turn_phone), style = PeeringText.subheadlineSemibold, color = PeeringColors.ink, textAlign = TextAlign.Center)
                Text(stringResource(R.string.session_fits_sideways), style = PeeringText.subheadline, color = PeeringColors.muted, textAlign = TextAlign.Center)
                Text(
                    stringResource(R.string.session_rotate),
                    style = PeeringText.subheadlineSemibold,
                    color = PeeringColors.onInk,
                    modifier = Modifier
                        .background(PeeringColors.ink, PillShape)
                        .tappable({
                            onDismiss()
                            activity?.requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_SENSOR_LANDSCAPE
                        })
                        .padding(horizontal = 18.dp, vertical = 9.dp),
                )
            }
        }
    }
}
