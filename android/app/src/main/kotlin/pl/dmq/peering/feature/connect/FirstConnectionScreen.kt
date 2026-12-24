package pl.dmq.peering.feature.connect

import android.animation.ValueAnimator
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.delay
import pl.dmq.peering.feature.settings.AiSetupLink
import pl.dmq.peering.R
import pl.dmq.peering.feature.pairing.PairingActions
import pl.dmq.peering.feature.pairing.PairingCodeScreen
import pl.dmq.peering.feature.pairing.PairingLayout
import pl.dmq.peering.ui.kit.StepDetail
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.peeringBackdrop

/** A pairing running inside the column: what it shows and what it can be asked. [waitsForPicture] is the beat after the computer approves. */
data class InlinePairing(
    val screen: PairingCodeScreen,
    val actions: PairingActions,
    val hostName: String?,
    val waitsForPicture: Boolean = false,
)

/**
 * Everything between the tour and a first picture as one column that ticks down its own list: install, open, choose a
 * computer, enter the code, approve. With [adding] it is the same column for one more computer, opened from "+".
 */
@Composable
fun FirstConnectionScreen(
    state: ConnectUiState,
    actions: ConnectActions,
    onSkip: () -> Unit,
    modifier: Modifier = Modifier,
    pairing: InlinePairing? = null,
    adding: Boolean = false,
) {
    val ticked = rememberTicks(found = state.listing.nearby.isNotEmpty())
    var entryOpen by rememberSaveable { mutableStateOf(false) }
    var addressOpen by rememberSaveable { mutableStateOf(false) }
    var arrived by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) {
        delay(ARRIVAL_DELAY_MS)
        arrived = true
    }
    PairingLayout(
        header = { Header(pairing, adding, Modifier.appearing(arrived, 0)) },
        footer = { Footer(pairing, adding, onSkip) },
        modifier = modifier.fillMaxSize().peeringBackdrop().windowInsetsPadding(WindowInsets.statusBars).imePadding(),
        spacing = if (adding) 22.dp else 28.dp,
        topPadding = if (adding) 4.dp else 48.dp,
    ) {
        FirstConnectionColumn(
            state, actions, pairing, ticked, adding, arrived,
            onEnterId = { entryOpen = true },
            onEnterAddress = { addressOpen = true },
        )
    }
    ConnectEntrySheets(state, actions, entryOpen, addressOpen, { entryOpen = it }, { addressOpen = it })
}

/** A found computer proves the first two steps, ticked one after the other: all at once they read as steps never asked. */
@Composable
private fun rememberTicks(found: Boolean): Int {
    var ticked by remember { mutableIntStateOf(0) }
    val haptics = LocalHapticFeedback.current
    LaunchedEffect(found) {
        if (!found) {
            ticked = 0
            return@LaunchedEffect
        }
        val moves = ValueAnimator.areAnimatorsEnabled()
        for ((count, wait) in listOf(1 to 700L, 2 to 450L)) {
            delay(if (moves) wait else 0L)
            ticked = count
            haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
        }
    }
    return ticked
}

@Composable
private fun Header(pairing: InlinePairing?, adding: Boolean, modifier: Modifier) {
    val done = pairing?.screen == PairingCodeScreen.Done
    Column(modifier, verticalArrangement = Arrangement.spacedBy(8.dp)) {
        val title = when {
            adding -> stringResource(R.string.add_mac_title)
            done -> stringResource(R.string.first_paired_with, pairing?.hostName ?: stringResource(R.string.first_your_mac))
            else -> stringResource(R.string.first_mac_title)
        }
        Text(title, style = PeeringText.display(size = 32f, tracking = -1f, lineHeight = 36f), color = PeeringColors.ink)
        StepDetail(
            stringResource(
                when {
                    !done -> R.string.first_mac_subtitle
                    pairing?.waitsForPicture == true -> R.string.first_waiting_picture
                    else -> R.string.first_opening
                },
            ),
        )
    }
}

@Composable
private fun ColumnScope.Footer(pairing: InlinePairing?, adding: Boolean, onSkip: () -> Unit) {
    if (pairing?.screen == PairingCodeScreen.Done) return
    if (pairing == null) AiSetupLink()
    // Adding a Mac has its own Cancel.
    if (adding) return
    val running = pairing != null && pairing.screen !is PairingCodeScreen.Failed
    TextButton(
        onClick = if (running) pairing.actions.onCancel else onSkip,
        modifier = Modifier.align(Alignment.CenterHorizontally).heightIn(min = 44.dp).padding(bottom = 8.dp),
        colors = ButtonDefaults.textButtonColors(contentColor = PeeringColors.muted),
    ) { Text(stringResource(if (running) R.string.pairing_code_cancel else R.string.first_later)) }
}

/** Each piece rises into place a beat after the one above it. */
@Composable
internal fun Modifier.appearing(arrived: Boolean, index: Int): Modifier {
    val moves = ValueAnimator.areAnimatorsEnabled()
    val shown by animateFloatAsState(if (arrived) 1f else 0f, tween(if (moves) ARRIVAL_MS else 0, delayMillis = if (moves) index * 60 else 0), label = "appearing")
    return graphicsLayer {
        alpha = shown
        translationY = (1f - shown) * 16.dp.toPx()
    }
}

private const val ARRIVAL_DELAY_MS = 60L
private const val ARRIVAL_MS = 400
