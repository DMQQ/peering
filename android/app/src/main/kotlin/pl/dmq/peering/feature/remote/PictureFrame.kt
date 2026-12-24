package pl.dmq.peering.feature.remote

import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.absolutePadding
import androidx.compose.foundation.layout.displayCutout
import androidx.compose.foundation.layout.displayCutoutPadding
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.unit.dp
import pl.dmq.peering.session.screen.layout.LandscapeSideInsets
import pl.dmq.peering.wire.PixelSize

/** Where the picture is drawn: clear of the camera cutout and, sideways with the chrome up, between the rails. */
@Composable
internal fun Modifier.pictureFrame(betweenRails: Boolean, picture: PixelSize?): Modifier {
    if (!betweenRails) return displayCutoutPadding()
    val density = LocalDensity.current
    val direction = LocalLayoutDirection.current
    val cutout = WindowInsets.displayCutout
    val left = cutout.getLeft(density, direction) / density.density.toDouble()
    val right = cutout.getRight(density, direction) / density.density.toDouble()
    val screen = LocalConfiguration.current
    val safe = maxOf(left, right)
    val sides = LandscapeSideInsets(safe, safe, housingIsTrailing = right > left, ChromeMetrics.panelWidth.value.toDouble(), GAP, EDGE_GAP)
    val (leading, trailing) = sides.around(picture?.width ?: 0.0, picture?.height ?: 0.0, screen.screenWidthDp.toDouble(), screen.screenHeightDp.toDouble())
    return absolutePadding(left = leading.dp, right = trailing.dp)
}

private const val GAP = 8.0
private const val EDGE_GAP = 16.0
