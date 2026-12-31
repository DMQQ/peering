package pl.dmq.peering.feature.agents

import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.EnterTransition
import androidx.compose.animation.ExitTransition
import androidx.compose.animation.SizeTransform
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.animation.togetherWith
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import pl.dmq.peering.session.agent.PendingApproval
import pl.dmq.peering.ui.kit.isShortScreen

/**
 * The bottom of a chat: [bar], or on a phone on its side the request the agent waits on in its place. On a taller screen
 * the request is a sheet over the chat. One presenter serves both, so turning the phone keeps the options picked so far.
 */
@Composable
internal fun ApprovalSlot(port: AgentsPort, sessionID: String?, approval: PendingApproval?, onDismiss: () -> Unit, bar: @Composable () -> Unit) {
    val scope = rememberCoroutineScope()
    val presenter = remember(port, sessionID, approval?.approvalID) {
        if (sessionID == null || approval == null) null else ApprovalPresenter(port, sessionID, approval, scope)
    }
    val standsInline = isShortScreen()
    val isStill = rememberReducedMotion()
    AnimatedContent(
        targetState = presenter.takeIf { standsInline },
        transitionSpec = {
            val slides = !isStill
            val enter = if (slides && targetState != null) slideInVertically { it } else EnterTransition.None
            val exit = if (slides && initialState != null) slideOutVertically { it } else ExitTransition.None
            (fadeIn() + enter) togetherWith (fadeOut() + exit) using SizeTransform(clip = false)
        },
        contentAlignment = Alignment.BottomCenter,
        label = "approval",
    ) { inline ->
        if (inline == null) bar() else ApprovalCard(inline, onSetAside = onDismiss)
    }
    if (!standsInline && presenter != null) ApprovalSheet(presenter, onDismiss)
}
