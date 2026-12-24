package pl.dmq.peering.feature.onboarding

import android.animation.ValueAnimator
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner

/** False with the system's animations off: then nothing moves and no clip plays. */
@Composable
internal fun rememberMoves(): Boolean = remember { ValueAnimator.areAnimatorsEnabled() }

/** True while the screen is in front, so clips rest when the app is left. */
@Composable
internal fun rememberInFront(): Boolean {
    val owner = LocalLifecycleOwner.current
    var inFront by remember { mutableStateOf(true) }
    DisposableEffect(owner) {
        val observer = LifecycleEventObserver { source, _ -> inFront = source.lifecycle.currentState.isAtLeast(Lifecycle.State.RESUMED) }
        owner.lifecycle.addObserver(observer)
        onDispose { owner.lifecycle.removeObserver(observer) }
    }
    return inFront
}
