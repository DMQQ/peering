package pl.dmq.peering.feature.pairing

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.GuideStepRow
import pl.dmq.peering.ui.kit.GuideStepState
import pl.dmq.peering.ui.theme.IconTile
import pl.dmq.peering.ui.kit.PeeringSpinner
import pl.dmq.peering.ui.kit.PrimaryButton
import pl.dmq.peering.ui.kit.StepDetail
import pl.dmq.peering.ui.theme.FailureNotice
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.peeringBackdrop

/** A computer paired by someone who has paired before: the first-connection steps from the code onward (PairingPrompt.swift). */
@Composable
fun PairingCodeContent(screen: PairingCodeScreen, actions: PairingActions, modifier: Modifier = Modifier, hostName: String? = null) {
    val failed = screen is PairingCodeScreen.Failed
    PairingLayout(
        header = {
            Text(
                hostName?.let { stringResource(R.string.pairing_code_title_named, it) } ?: stringResource(R.string.pairing_code_title),
                style = PeeringText.display(size = 30f, tracking = -1f),
                color = PeeringColors.ink,
            )
        },
        footer = { if (!failed && screen != PairingCodeScreen.Done) CancelLink(actions.onCancel) },
        modifier = modifier.peeringBackdrop().windowInsetsPadding(WindowInsets.statusBars).imePadding(),
    ) {
        if (screen is PairingCodeScreen.Failed) Failure(screen, actions) else Steps(screen, actions, hostName)
    }
}

@Composable
private fun Steps(screen: PairingCodeScreen, actions: PairingActions, hostName: String?) {
    val entering = screen as? PairingCodeScreen.EnteringCode
    val done = screen == PairingCodeScreen.Done
    val connecting = screen == PairingCodeScreen.Connecting
    val name = hostName ?: stringResource(R.string.first_your_mac)
    Column {
        GuideStepRow(1, if (connecting) GuideStepState.Current else GuideStepState.Done, stringResource(R.string.pairing_mac_found)) {
            if (connecting) PeeringSpinner(color = PeeringColors.ink) else StepDetail(stringResource(R.string.pairing_step_found_detail_named, name))
        }
        val code = when {
            entering != null -> GuideStepState.Current
            connecting -> GuideStepState.Pending
            else -> GuideStepState.Done
        }
        GuideStepRow(2, code, stringResource(R.string.pairing_step_code), Modifier.keptInView(entering != null)) {
            if (entering != null) PairingCodeEntry(entering, actions, hostName) else if (!connecting) StepDetail(stringResource(R.string.pairing_step_code_done))
        }
        val approve = when {
            done -> GuideStepState.Done
            screen == PairingCodeScreen.Waiting -> GuideStepState.Current
            else -> GuideStepState.Pending
        }
        GuideStepRow(3, approve, approveTitle(actions), Modifier.keptInView(screen == PairingCodeScreen.Waiting)) {
            if (screen == PairingCodeScreen.Waiting) PairingApproveDetail(actions, hostName)
        }
        GuideStepRow(4, if (done) GuideStepState.Done else GuideStepState.Pending, stringResource(R.string.pairing_step_connected), isLast = true) {
            StepDetail(stringResource(R.string.pairing_mac_opens))
        }
    }
}

@Composable
internal fun Failure(screen: PairingCodeScreen.Failed, actions: PairingActions) {
    Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(16.dp)) {
        IconTile(AppIcons.warning, size = 56.dp)
        FailureNotice(screen.message.text(), screen.details)
        PrimaryButton(stringResource(R.string.pairing_code_back), actions.onFinished)
    }
}

@Composable
private fun ColumnScope.CancelLink(onCancel: () -> Unit) {
    TextButton(
        onClick = onCancel,
        modifier = Modifier.align(Alignment.CenterHorizontally).heightIn(min = 44.dp).padding(bottom = 8.dp),
        colors = ButtonDefaults.textButtonColors(contentColor = PeeringColors.muted),
    ) { Text(stringResource(R.string.pairing_code_cancel)) }
}
