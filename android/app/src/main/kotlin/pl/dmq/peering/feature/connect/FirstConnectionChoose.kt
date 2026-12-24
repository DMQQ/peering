package pl.dmq.peering.feature.connect

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.delay
import pl.dmq.peering.R
import pl.dmq.peering.feature.pairing.PairingCodeScreen
import pl.dmq.peering.feature.pairing.text
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.MacThumbnail
import pl.dmq.peering.ui.kit.Motion
import pl.dmq.peering.ui.kit.PeeringSpinner
import pl.dmq.peering.ui.kit.StepDetail
import pl.dmq.peering.ui.kit.tappable
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.StepBoxShape
import pl.dmq.peering.ui.kit.rowSurface

/** A step's controls, in a filled box when the column is the one opened from "+". */
@Composable
internal fun StepBox(adding: Boolean, content: @Composable () -> Unit) {
    val box = if (adding) Modifier.background(PeeringColors.surface, StepBoxShape).padding(14.dp) else Modifier
    Column(Modifier.fillMaxWidth().then(box), verticalArrangement = Arrangement.spacedBy(10.dp)) { content() }
}

/** A raised tile on the open page; inside a box it is a flat row, or cards would nest. */
private fun Modifier.choiceSurface(adding: Boolean): Modifier = if (adding) this else rowSurface()

@Composable
internal fun ChooseContent(
    state: ConnectUiState,
    actions: ConnectActions,
    pairing: InlinePairing?,
    ready: Boolean,
    adding: Boolean,
    onEnterId: () -> Unit,
    onEnterAddress: () -> Unit,
) {
    val screen = pairing?.screen
    val name = pairing?.hostName ?: stringResource(R.string.first_your_mac)
    when {
        screen == null || screen is PairingCodeScreen.Failed -> {
            val found = state.listing.nearby
            if (found.isEmpty() || !ready) Waiting(stringResource(R.string.first_mac_looking))
            AnimatedVisibility(found.isNotEmpty() && ready, enter = Motion.enter, exit = Motion.leave) {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    found.forEach { host -> NearbyChoice(host, adding) { actions.onPair(host.id) } }
                }
            }
            if (screen is PairingCodeScreen.Failed) Text(screen.message.text(), style = PeeringText.caption, color = PeeringColors.danger)
            Alternatives(actions, adding, onEnterId, onEnterAddress)
        }
        screen == PairingCodeScreen.Connecting -> Waiting(stringResource(R.string.first_connecting_to, name))
        else -> StepDetail(stringResource(R.string.pairing_step_found_detail_named, name))
    }
}

@Composable
private fun Waiting(text: String) {
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        PeeringSpinner(color = PeeringColors.ink)
        StepDetail(text)
    }
}

@Composable
private fun NearbyChoice(host: HostRow, adding: Boolean, onClick: () -> Unit) {
    Row(
        Modifier.fillMaxWidth().heightIn(min = 56.dp).choiceSurface(adding).tappable(onClick).padding(horizontal = 14.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        MacThumbnail(host.id, offline = false, displayWidth = 46.dp)
        Column(Modifier.weight(1f)) {
            Text(host.name ?: stringResource(R.string.connect_unnamed_host), style = PeeringText.subheadlineSemibold, color = PeeringColors.ink)
            Text(stringResource(R.string.first_tap_to_connect), style = PeeringText.caption, color = PeeringColors.muted)
        }
        Icon(AppIcons.chevronRight, null, tint = PeeringColors.muted, modifier = Modifier.size(14.dp))
    }
}

@Composable
private fun Alternatives(actions: ConnectActions, adding: Boolean, onEnterId: () -> Unit, onEnterAddress: () -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            val scan = actions.onScan
            if (scan != null) Alternative(stringResource(R.string.first_scan_qr), AppIcons.qrScanner, scan, Modifier.weight(1f).choiceSurface(adding))
            Alternative(stringResource(R.string.first_enter_address), AppIcons.keyboard, onEnterAddress, Modifier.weight(1f).choiceSurface(adding))
        }
        Alternative(stringResource(R.string.first_other_network), AppIcons.globe, onEnterId, Modifier.fillMaxWidth().choiceSurface(adding))
    }
}

@Composable
private fun Alternative(title: String, icon: ImageVector, onClick: () -> Unit, modifier: Modifier) {
    Row(
        modifier.heightIn(min = 44.dp).tappable(onClick).padding(horizontal = 8.dp),
        horizontalArrangement = Arrangement.Center,
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(icon, null, tint = PeeringColors.ink, modifier = Modifier.size(16.dp))
        Spacer(Modifier.width(6.dp))
        Text(title, style = PeeringText.footnote.copy(fontWeight = FontWeight.Medium), color = PeeringColors.ink, textAlign = TextAlign.Center)
    }
}

@Composable
internal fun InstallLink(adding: Boolean) {
    val uri = LocalUriHandler.current
    val clipboard = LocalClipboardManager.current
    val address = stringResource(R.string.tour_download_address)
    var copied by remember { mutableStateOf(false) }
    LaunchedEffect(copied) {
        if (copied) {
            delay(2_000)
            copied = false
        }
    }
    Row(Modifier.fillMaxWidth().choiceSurface(adding), verticalAlignment = Alignment.CenterVertically) {
        Row(
            Modifier.weight(1f).heightIn(min = 48.dp).tappable({ uri.openUri("https://$address") }).padding(start = 14.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(address, style = PeeringText.subheadlineSemibold, color = PeeringColors.ink, modifier = Modifier.weight(1f), maxLines = 1)
            Icon(AppIcons.openExternal, null, tint = PeeringColors.muted, modifier = Modifier.padding(horizontal = 8.dp).size(16.dp))
        }
        Box(
            Modifier.size(48.dp).tappable({
                clipboard.setText(AnnotatedString(address))
                copied = true
            }),
            contentAlignment = Alignment.Center,
        ) {
            Icon(
                if (copied) AppIcons.check else AppIcons.copy,
                stringResource(if (copied) R.string.tour_download_copied else R.string.tour_download_copy),
                tint = if (copied) PeeringColors.ink else PeeringColors.muted,
                modifier = Modifier.size(18.dp),
            )
        }
    }
}
