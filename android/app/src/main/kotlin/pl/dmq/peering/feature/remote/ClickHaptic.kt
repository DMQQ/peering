package pl.dmq.peering.feature.remote

import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import pl.dmq.peering.session.screen.pointer.PointerDriver

/** The light tick a click on the computer gives the hand. The phone's own touch feedback setting turns it off. */
@Composable
internal fun ClickHaptic(driver: PointerDriver) {
    val haptics = LocalHapticFeedback.current
    DisposableEffect(driver, haptics) {
        driver.onClicked = { haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove) }
        onDispose { driver.onClicked = null }
    }
}
