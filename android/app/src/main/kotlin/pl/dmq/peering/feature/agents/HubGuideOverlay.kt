package pl.dmq.peering.feature.agents

import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.MutableTransitionState
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.scaleOut
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.unit.dp
import pl.dmq.peering.feature.remote.belowHubSwitcher
import pl.dmq.peering.ui.kit.tappable
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.peeringShapes

/** A hub page's guide, bursting open from where its help button is, over a dimmed page. */
@Composable
internal fun HubGuideOverlay(guide: HubGuidePresenter, card: @Composable (onDismiss: () -> Unit) -> Unit) {
    LaunchedEffect(guide) { guide.openIfUnseen() }
    BackHandler(enabled = guide.isOpen, onBack = guide::close)
    val shown = remember { MutableTransitionState(false) }
    shown.targetState = guide.isOpen
    val corner = TransformOrigin(1f, 0f)
    AnimatedVisibility(visibleState = shown, enter = fadeIn(), exit = fadeOut()) {
        Box(Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.4f)).tappable(onClick = guide::close))
    }
    AnimatedVisibility(
        visibleState = shown,
        enter = scaleIn(initialScale = 0.2f, transformOrigin = corner) + fadeIn(),
        exit = scaleOut(targetScale = 0.2f, transformOrigin = corner) + fadeOut(),
    ) {
        Box(Modifier.fillMaxSize().belowHubSwitcher().padding(16.dp), contentAlignment = Alignment.TopEnd) {
            Box(Modifier.widthIn(max = 420.dp).background(PeeringColors.backdrop, peeringShapes.medium)) { card(guide::close) }
        }
    }
}
