package pl.dmq.peering.feature.remote.dock

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.hapticfeedback.HapticFeedback
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.onLongClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.delay
import pl.dmq.peering.R
import pl.dmq.peering.feature.remote.ApplicationIcon
import pl.dmq.peering.ui.kit.PeeringSpinner
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.peeringShapes

/** The Mac's apps the dock offers, or null where there is nothing to offer them from (a host with no Dock, a screen without a session). */
internal val LocalDockApps = compositionLocalOf<DockApps?> { null }

private val IconSize = 40.dp

/**
 * One of the Mac's apps in the dock: its icon with a dot under it while it runs, a ring while it is the picture, and a
 * spinner over it until the Mac has it in view. A tap opens it, or gives the whole screen back when it is already in view,
 * and asks which window when it has several; a hold opens its card, and the same finger can slide into the card and lift on what it wants.
 */
@Composable
internal fun DockAppButton(apps: DockApps, app: DockApp, card: DockCardState, modifier: Modifier = Modifier) {
    val pending by apps.launches.collectAsState()
    PruneWhenDue(pending, apps::pruneLaunches)
    val launching = apps.isLaunching(app)
    val inView = apps.isInView(app)
    val haptics = LocalHapticFeedback.current
    val state = when {
        launching -> stringResource(R.string.dock_app_opening)
        app.isRunning -> stringResource(R.string.dock_app_is_open)
        else -> null
    }
    val pick = { anchor: Float -> if (apps.offersWindowChoice(app)) card.show(app.bundleIdentifier, anchor) else apps.tap(app) }
    val windowsLabel = stringResource(R.string.dock_app_windows)
    Box(
        modifier
            .holdForCard(app, card, haptics, enabled = !launching || inView, onTap = pick)
            .semantics {
                role = Role.Button
                selected = inView
                contentDescription = app.title
                state?.let { stateDescription = it }
                onClick { pick(card.anchorX); true }
                onLongClick(windowsLabel) { card.show(app.bundleIdentifier, card.anchorX); true }
            },
        contentAlignment = Alignment.Center,
    ) {
        Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(3.dp, Alignment.CenterVertically)) {
            Box(
                Modifier.size(IconSize).clip(peeringShapes.small).then(if (inView) Modifier.border(3.dp, PeeringColors.accent, peeringShapes.small) else Modifier),
                contentAlignment = Alignment.Center,
            ) {
                ApplicationIcon(app.iconData, IconSize)
                if (launching) LaunchOverlay()
            }
            Box(Modifier.size(4.dp).background(if (app.isRunning) PeeringColors.ink.copy(alpha = 0.75f) else Color.Transparent, CircleShape))
        }
    }
}

private fun LayoutCoordinates.middleX(): Float = positionInRoot().x + size.width / 2f

/** A tap, or a hold that opens the card and then reports where the finger goes until it lifts. */
@Composable
private fun Modifier.holdForCard(app: DockApp, card: DockCardState, haptics: HapticFeedback, enabled: Boolean, onTap: (anchor: Float) -> Unit): Modifier {
    var placed by remember { mutableStateOf<LayoutCoordinates?>(null) }
    val tap by rememberUpdatedState(onTap)
    val enabledNow by rememberUpdatedState(enabled)
    return onGloballyPositioned { placed = it }.pointerInput(app.bundleIdentifier) {
        awaitEachGesture {
            val down = awaitFirstDown()
            var moved = false
            val early = withTimeoutOrNull(HOLD_MILLIS) {
                while (true) {
                    val change = awaitPointerEvent().changes.firstOrNull { it.id == down.id } ?: return@withTimeoutOrNull false
                    if ((change.position - down.position).getDistance() > viewConfiguration.touchSlop) moved = true
                    if (moved || change.isConsumed) return@withTimeoutOrNull false
                    if (!change.pressed) return@withTimeoutOrNull true
                }
                @Suppress("UNREACHABLE_CODE") false
            }
            if (early != null) {
                if (early && enabledNow) {
                    haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                    placed?.let { tap(it.middleX()) }
                }
                return@awaitEachGesture
            }
            haptics.performHapticFeedback(HapticFeedbackType.LongPress)
            val at = placed ?: return@awaitEachGesture
            card.show(app.bundleIdentifier, at.middleX())
            var slid = false
            while (true) {
                val change = awaitPointerEvent().changes.firstOrNull { it.id == down.id } ?: break
                change.consume()
                if ((change.position - down.position).getDistance() > viewConfiguration.touchSlop) slid = true
                if (!change.pressed) break
                if (slid && card.slide(at.positionInRoot() + change.position)) haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
            }
            card.release()
        }
    }
}

@Composable
private fun LaunchOverlay() {
    Box(Modifier.fillMaxSize().background(PeeringColors.onInk.copy(alpha = 0.5f)), contentAlignment = Alignment.Center) {
        PeeringSpinner(size = 18.dp)
    }
}

/** Forgets a launch that was never answered once its time is up, which is also what makes a spinner look again and stop. */
@Composable
internal fun PruneWhenDue(pending: PendingLaunches?, prune: () -> Unit) {
    LaunchedEffect(pending) {
        if (pending != null && !pending.isEmpty) {
            delay(((PendingLaunches.TIMEOUT_SECONDS + PRUNE_SLACK_SECONDS) * MILLIS).toLong())
            prune()
        }
    }
}

private const val HOLD_MILLIS = 350L
private const val PRUNE_SLACK_SECONDS = 0.2
private const val MILLIS = 1000
