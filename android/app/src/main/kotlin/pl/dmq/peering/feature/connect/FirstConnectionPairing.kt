package pl.dmq.peering.feature.connect

import androidx.compose.foundation.layout.Column
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import pl.dmq.peering.R
import pl.dmq.peering.feature.pairing.PairingApproveDetail
import pl.dmq.peering.feature.pairing.PairingCodeEntry
import pl.dmq.peering.feature.pairing.PairingCodeScreen
import pl.dmq.peering.feature.pairing.approveTitle
import pl.dmq.peering.feature.pairing.keptInView
import pl.dmq.peering.ui.kit.GuideStepRow
import pl.dmq.peering.ui.kit.GuideStepState
import pl.dmq.peering.ui.kit.StepDetail

/** The five numbered steps, the code and the approval included once a pairing is running. */
@Composable
internal fun FirstConnectionColumn(
    state: ConnectUiState,
    actions: ConnectActions,
    pairing: InlinePairing?,
    ticked: Int,
    adding: Boolean,
    arrived: Boolean,
    onEnterId: () -> Unit,
    onEnterAddress: () -> Unit,
) {
    val screen = pairing?.screen
    val running = screen != null && screen !is PairingCodeScreen.Failed
    val done = if (running) 2 else ticked
    val steps = firstConnectionSteps(screen, listReady = ticked >= 2)
    val current = currentStep(screen, ticked)
    @Composable
    fun step(number: Int): Modifier = Modifier.keptInView(number == current)
    Column {
        GuideStepRow(1, if (done >= 1) GuideStepState.Done else GuideStepState.Current, stringResource(R.string.first_mac_install), step(1).appearing(arrived, 1)) {
            if (done < 1) StepBox(adding) {
                StepDetail(stringResource(R.string.first_mac_install_detail))
                InstallLink(adding)
            }
        }
        GuideStepRow(2, if (done >= 2) GuideStepState.Done else GuideStepState.Current, stringResource(R.string.first_step_open), step(2).appearing(arrived, 2)) {
            if (done < 2) StepBox(adding) { StepDetail(stringResource(R.string.first_mac_keep_awake)) }
        }
        GuideStepRow(3, steps.choose, stringResource(R.string.first_mac_choose), step(3).appearing(arrived, 3)) {
            StepBox(adding) { ChooseContent(state, actions, pairing, ticked >= 2, adding, onEnterId, onEnterAddress) }
        }
        GuideStepRow(4, steps.code, stringResource(R.string.pairing_step_code), step(4).appearing(arrived, 4)) {
            when {
                screen is PairingCodeScreen.EnteringCode -> PairingCodeEntry(screen, pairing.actions, pairing.hostName)
                steps.code == GuideStepState.Done -> StepDetail(stringResource(R.string.pairing_step_code_done))
            }
        }
        val title = pairing?.let { approveTitle(it.actions) } ?: stringResource(R.string.pairing_mac_approve)
        GuideStepRow(5, steps.approve, title, step(5).appearing(arrived, 5), isLast = true) {
            if (screen == PairingCodeScreen.Waiting) PairingApproveDetail(pairing.actions, pairing.hostName)
        }
    }
}
