package pl.dmq.peering.feature.connect

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.selection.toggleable
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.session.hosts.ComputerFrame
import pl.dmq.peering.session.hosts.HostPicture
import pl.dmq.peering.ui.kit.CardShape
import pl.dmq.peering.ui.kit.MacThumbnail
import pl.dmq.peering.ui.kit.PeeringSheet
import pl.dmq.peering.ui.kit.PeeringSwitch
import pl.dmq.peering.ui.kit.computer.LocalHostPictures
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText

/** Which computer a paired host is drawn as: the one it says it is, or one picked here. */
@Composable
internal fun ComputerPictureSheet(hostId: String, onPick: (ComputerFrame?) -> Unit, onDismiss: () -> Unit) {
    val picture = LocalHostPictures.current[hostId] ?: HostPicture()
    PeeringSheet(onDismiss, title = stringResource(R.string.mac_picture), scrollable = true) {
        ComputerPictureChoices(hostId, picture, onPick)
    }
}

@Composable
internal fun ComputerPictureChoices(hostId: String, picture: HostPicture, onPick: (ComputerFrame?) -> Unit) {
    Column(Modifier.fillMaxWidth().padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        AutomaticCard(picture, onPick)
        Column(Modifier.selectableGroup(), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            for (row in TILES) {
                Row(Modifier.height(IntrinsicSize.Min), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    for (frame in row) Tile(hostId, frame, picture.shown == frame, Modifier.weight(1f).fillMaxHeight()) { onPick(frame) }
                }
            }
        }
    }
}

private val TILES = listOf(
    listOf(ComputerFrame.MacBook, ComputerFrame.OlderMacBook),
    listOf(ComputerFrame.IMac, ComputerFrame.MacMini),
    listOf(ComputerFrame.WindowsPc),
)

@Composable
private fun AutomaticCard(picture: HostPicture, onPick: (ComputerFrame?) -> Unit) {
    val isAutomatic = picture.picked == null
    Row(
        Modifier.fillMaxWidth()
            .clip(CardShape)
            .background(PeeringColors.surface)
            .toggleable(isAutomatic, role = Role.Switch) { on -> onPick(if (on) null else picture.automatic) }
            .padding(horizontal = 16.dp, vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(stringResource(R.string.computer_picture_automatic), style = PeeringText.headline, color = PeeringColors.ink)
            Text(automaticDetail(picture), style = PeeringText.footnote, color = PeeringColors.muted)
        }
        PeeringSwitch(isAutomatic, onCheckedChange = null)
    }
}

@Composable
private fun automaticDetail(picture: HostPicture): String =
    if (picture.model == null && !picture.isWindows) {
        stringResource(R.string.computer_picture_unreported)
    } else {
        stringResource(R.string.computer_picture_reported, stringResource(picture.automatic.nameRes))
    }

@Composable
private fun Tile(hostId: String, frame: ComputerFrame, isSelected: Boolean, modifier: Modifier, onPick: () -> Unit) {
    Column(
        modifier
            .clip(CardShape)
            .background(if (isSelected) PeeringColors.accent.copy(alpha = 0.22f) else PeeringColors.surface)
            .selectable(isSelected, role = Role.RadioButton, onClick = onPick)
            .padding(horizontal = 8.dp, vertical = 14.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp, Alignment.CenterVertically),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        MacThumbnail(hostId, offline = false, displayWidth = 100.dp, frame = frame)
        Text(stringResource(frame.nameRes), style = PeeringText.footnoteMedium, color = PeeringColors.ink, textAlign = TextAlign.Center)
    }
}

private val ComputerFrame.nameRes: Int
    get() = when (this) {
        ComputerFrame.MacBook -> R.string.computer_macbook
        ComputerFrame.OlderMacBook -> R.string.computer_older_macbook
        ComputerFrame.IMac -> R.string.computer_imac
        ComputerFrame.MacMini -> R.string.computer_mac_mini
        ComputerFrame.WindowsPc -> R.string.computer_windows_pc
    }
