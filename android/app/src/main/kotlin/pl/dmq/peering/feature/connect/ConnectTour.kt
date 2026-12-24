package pl.dmq.peering.feature.connect

import androidx.compose.runtime.Composable
import androidx.compose.ui.res.stringResource
import pl.dmq.peering.R
import pl.dmq.peering.ui.kit.TourStepText

internal enum class ConnectTourTarget { FirstPairing, Macs }

@Composable
internal fun connectTourSteps(): List<Pair<Any, TourStepText>> = listOf(
    ConnectTourTarget.FirstPairing to TourStepText(stringResource(R.string.coach_first_title), stringResource(R.string.coach_first_detail)),
    ConnectTourTarget.Macs to TourStepText(stringResource(R.string.mac_your_macs), stringResource(R.string.coach_macs_detail)),
)
