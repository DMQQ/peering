package pl.dmq.peering.feature.connect

import androidx.compose.runtime.Composable
import pl.dmq.peering.feature.pairing.HostIdEntrySheet

/** The two ways to name a computer that was not found: its ID or code, or its address. */
@Composable
internal fun ConnectEntrySheets(
    state: ConnectUiState,
    actions: ConnectActions,
    entryOpen: Boolean,
    addressOpen: Boolean,
    setEntryOpen: (Boolean) -> Unit,
    setAddressOpen: (Boolean) -> Unit,
) {
    if (entryOpen) {
        HostIdEntrySheet(
            state = state.entry,
            onTextChanged = actions.onEntryTextChanged,
            onSubmit = actions.onEntrySubmit,
            onScan = actions.onScan?.let { scan -> { setEntryOpen(false); scan() } },
            onDismiss = { setEntryOpen(false) },
            busy = state.isBusy,
        )
    }
    if (addressOpen) {
        ManualAddressSheet(
            onConnect = { host, port -> setAddressOpen(false); actions.onConnectAddress(host, port) },
            onDismiss = { setAddressOpen(false) },
        )
    }
}
