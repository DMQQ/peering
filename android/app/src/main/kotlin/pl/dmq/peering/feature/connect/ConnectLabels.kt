package pl.dmq.peering.feature.connect

import androidx.compose.runtime.Composable
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import pl.dmq.peering.R

@Composable
internal fun ConnectMessage.text(): String = when (this) {
    ConnectMessage.ForgetFailed -> stringResource(R.string.connect_forget_failed)
    ConnectMessage.WakeNoAddress -> stringResource(R.string.connect_wake_no_address)
    ConnectMessage.WakeUnreadable -> stringResource(R.string.connect_wake_unreadable)
    is ConnectMessage.WakeSent -> pluralStringResource(R.plurals.connect_wake_sent, count, count)
}
