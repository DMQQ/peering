package pl.dmq.peering.feature.remote

import android.os.Build
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.ui.kit.computer.ComputerPicture
import pl.dmq.peering.ui.kit.computer.LocalComputerFrame
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PillShape

/** The connected computer: its wallpaper behind a small drawn computer, and the connection's state as a dot on the rim. */
@Composable
internal fun ComputerAvatar(wallpaper: ImageBitmap?, overlay: SessionOverlayState, size: Dp, modifier: Modifier = Modifier, shape: Shape = PillShape) {
    val health = RouteHealth.of(overlay)
    val description = stringResource(
        when {
            overlay.slowConnection -> R.string.remote_dot_slow
            health == RouteHealth.GOOD -> R.string.remote_dot_connected
            health == RouteHealth.DEGRADED -> R.string.remote_dot_degraded
            else -> R.string.remote_dot_broken
        },
    )
    Box(modifier.size(size).semantics { contentDescription = description }) {
        Box(
            Modifier.fillMaxSize()
                .clip(shape)
                .background(Brush.verticalGradient(listOf(Color.White.copy(alpha = 0.22f), Color.White.copy(alpha = 0.08f))))
                .border(1.dp, Color.White.copy(alpha = 0.22f), shape),
            contentAlignment = Alignment.Center,
        ) {
            if (wallpaper != null) Backdrop(wallpaper)
            val frame = LocalComputerFrame.current
            ComputerPicture(frame, displayWidth = size * DRAWING_WIDTH) {
                if (!frame.hasScreen) return@ComputerPicture
                if (wallpaper == null) {
                    Box(Modifier.fillMaxSize().background(Color.White.copy(alpha = 0.14f)))
                } else {
                    Image(wallpaper, contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
                }
            }
        }
        Box(
            Modifier.align(Alignment.BottomEnd).offset(2.dp, 2.dp).clip(PillShape).background(Color.Black.copy(alpha = 0.7f)).padding(2.dp)
                .size(11.dp).clip(PillShape).background(health.colour),
        )
    }
}

@Composable
private fun Backdrop(wallpaper: ImageBitmap) {
    val blur = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) Modifier.blur(6.dp) else Modifier
    Image(wallpaper, contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize().then(blur))
    Box(Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.3f)))
}

private val RouteHealth.colour: Color
    get() = when (this) {
        RouteHealth.GOOD -> PeeringColors.added
        RouteHealth.DEGRADED -> PeeringColors.caution
        RouteHealth.BROKEN -> PeeringColors.danger
    }

private const val DRAWING_WIDTH = 0.52f
