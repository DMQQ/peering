package pl.dmq.peering.feature.remote

import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.Dp

@Composable
internal fun Modifier.measuredHeight(onHeight: (Dp) -> Unit): Modifier {
    val density = LocalDensity.current
    return onSizeChanged { onHeight(with(density) { it.height.toDp() }) }
}
