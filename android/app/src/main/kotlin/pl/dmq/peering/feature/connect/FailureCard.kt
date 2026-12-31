package pl.dmq.peering.feature.connect

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.PrimaryButton
import pl.dmq.peering.ui.kit.ResetPairingsButton
import pl.dmq.peering.ui.kit.TonalButton
import pl.dmq.peering.ui.kit.cardBackground
import pl.dmq.peering.ui.theme.IconTile
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText

/** A card for something that happened, with a close button. */
@Composable
internal fun NoticeCard(
    message: String,
    onDismiss: (() -> Unit)?,
    modifier: Modifier = Modifier,
    title: String? = null,
    isFailure: Boolean = true,
    buttons: (@Composable () -> Unit)? = null,
) {
    Row(modifier.fillMaxWidth().cardBackground().padding(16.dp), verticalAlignment = Alignment.Top, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        if (isFailure) IconTile(AppIcons.warning, tint = PeeringColors.danger) else IconTile(AppIcons.checkCircle)
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(5.dp)) {
            if (title != null) Text(title, style = PeeringText.subheadlineSemibold, color = PeeringColors.ink)
            Text(message, style = PeeringText.caption, color = PeeringColors.muted)
            buttons?.invoke()
        }
        if (onDismiss != null) {
            IconButton(onClick = onDismiss, modifier = Modifier.size(28.dp)) {
                Icon(AppIcons.close, stringResource(R.string.failure_dismiss), tint = PeeringColors.muted, modifier = Modifier.size(16.dp))
            }
        }
    }
}

/** Why the last connection failed, and what can be done about it (HostPickerView+Failure.swift). */
@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun FailureCard(failure: HomeFailure, detail: String, home: ConnectHome, onRetry: (hostId: String) -> Unit, onSearchNearby: () -> Unit) {
    val card = FailureCardSpec.of(failure)
    NoticeCard(message = card.message.text(failure, detail), onDismiss = home.onAcknowledgeFailure, title = card.title.text()) {
        FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            failure.hostId?.takeIf { card.retry }?.let { hostId ->
                PrimaryButton(
                    onClick = {
                        // Read, or the card would stay up beside a computer that can only be waited for.
                        home.onAcknowledgeFailure()
                        onRetry(hostId)
                    },
                ) { Text(stringResource(R.string.failure_retry), style = PeeringText.captionSemibold) }
            }
            if (card.takeOver) {
                TonalButton(onClick = home.onTakeOver) { Text(stringResource(R.string.failure_take_over), style = PeeringText.captionSemibold) }
            }
            if (card.searchNearby) {
                TonalButton(onClick = onSearchNearby) { Text(stringResource(R.string.failure_search_nearby), style = PeeringText.captionSemibold) }
            }
        }
    }
}

/** Stays until a launch gets a key, so it cannot be closed. */
@Composable
internal fun IdentityMissingCard() {
    val message = stringResource(R.string.identity_missing_text) + "\n" + stringResource(R.string.identity_missing_retry)
    NoticeCard(message, onDismiss = null, title = stringResource(R.string.identity_missing_title))
}

@Composable
internal fun PairingsUnreadableCard(home: ConnectHome) {
    val reset = home.onResetPairings
    NoticeCard(
        message = stringResource(if (reset != null) R.string.pairings_damaged else R.string.pairings_unavailable),
        onDismiss = home.onDismissUnreadable,
        title = stringResource(R.string.failure_pairings_title),
        buttons = reset?.let { { ResetPairingsButton(it) } },
    )
}

@Composable
private fun FailureCardSpec.Title.text(): String = stringResource(
    when (this) {
        FailureCardSpec.Title.InUse -> R.string.failure_in_use
        FailureCardSpec.Title.CouldNotConnect -> R.string.failure_could_not_connect
        FailureCardSpec.Title.NoMacAnswered -> R.string.failure_no_mac_answered
        FailureCardSpec.Title.NotAvailable -> R.string.failure_not_available
        FailureCardSpec.Title.IdentityChanged -> R.string.failure_identity_changed
        FailureCardSpec.Title.WrongMac -> R.string.failure_wrong_mac
        FailureCardSpec.Title.UpdateThisApp -> R.string.failure_update_app
        FailureCardSpec.Title.UpdateTheMac -> R.string.failure_update_mac
        FailureCardSpec.Title.RelayUnavailable -> R.string.failure_relay_unavailable
    },
)

@Composable
private fun FailureCardSpec.Message.text(failure: HomeFailure, detail: String): String = when (this) {
    FailureCardSpec.Message.Detail -> detail
    FailureCardSpec.Message.NothingRegistered -> stringResource(R.string.failure_nothing_registered, failure.pairingId.orEmpty())
    FailureCardSpec.Message.NotConnectedToRelay -> stringResource(R.string.failure_not_available_text)
    FailureCardSpec.Message.AppOutdated -> stringResource(R.string.failure_update_app_text)
    FailureCardSpec.Message.MacOutdated -> stringResource(R.string.failure_update_mac_text)
    FailureCardSpec.Message.RelayDetail -> stringResource(R.string.failure_relay_unavailable_text, detail)
}
