package pl.dmq.peering.feature.sessionmode

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.systemBars
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import pl.dmq.peering.R
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.ControlToggle
import pl.dmq.peering.ui.kit.ReadableWidth
import pl.dmq.peering.ui.kit.SessionIcons
import pl.dmq.peering.ui.kit.cardBackground
import pl.dmq.peering.ui.kit.tappable
import pl.dmq.peering.ui.theme.IconTile
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.peeringBackdrop

/** Asks how to use the computer that just connected: three tiles sharing the height, side by side on a short screen. */
@Composable
fun ModePicker(
    available: List<SessionMode>,
    hostName: String?,
    asksEveryTime: Boolean,
    onAsksChange: (Boolean) -> Unit,
    onPick: (SessionMode) -> Unit,
    modifier: Modifier = Modifier,
) {
    val isShort = LocalConfiguration.current.screenHeightDp < SHORT_SCREEN_DP
    ReadableWidth(modifier.peeringBackdrop(), max = if (isShort) 900.dp else 560.dp) {
        Column(
            Modifier.fillMaxSize().windowInsetsPadding(WindowInsets.systemBars).padding(horizontal = 18.dp).padding(top = 16.dp, bottom = 16.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            Text(
                hostName ?: stringResource(R.string.mode_picker_title),
                style = PeeringText.display(size = if (isShort) 22f else 34f, tracking = -1f),
                color = PeeringColors.ink,
            )
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                ControlToggle(stringResource(R.string.mode_picker_ask), SessionIcons.apps, asksEveryTime, onAsksChange)
                Text(
                    stringResource(R.string.mode_picker_ask_footer),
                    style = PeeringText.footnote,
                    color = PeeringColors.muted,
                    modifier = Modifier.padding(horizontal = 4.dp),
                )
            }
            if (isShort) {
                Row(Modifier.weight(1f), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    available.forEach { ModeTile(it, iconSize = 40.dp, onPick, Modifier.weight(1f).fillMaxHeight()) }
                }
            } else {
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    available.forEach { ModeTile(it, iconSize = 56.dp, onPick, Modifier.weight(1f).fillMaxWidth()) }
                }
            }
        }
    }
}

@Composable
private fun ModeTile(mode: SessionMode, iconSize: Dp, onPick: (SessionMode) -> Unit, modifier: Modifier) {
    Column(modifier.cardBackground().tappable({ onPick(mode) }).padding(22.dp)) {
        IconTile(mode.icon(), size = iconSize)
        Spacer(Modifier.weight(1f))
        Text(stringResource(mode.titleRes()), style = PeeringText.title3.copy(fontSize = 22.sp, fontWeight = FontWeight.SemiBold), color = PeeringColors.ink)
        Text(stringResource(mode.bodyRes()), style = PeeringText.subheadline, color = PeeringColors.muted, modifier = Modifier.padding(top = 4.dp))
    }
}

private const val SHORT_SCREEN_DP = 500

private fun SessionMode.icon(): ImageVector = when (this) {
    SessionMode.SCREEN -> AppIcons.fit
    SessionMode.WORKSPACE -> SessionIcons.terminal
    SessionMode.REMOTE -> SessionIcons.hand
}

private fun SessionMode.titleRes(): Int = when (this) {
    SessionMode.SCREEN -> R.string.mode_screen_title
    SessionMode.WORKSPACE -> R.string.mode_workspace_title
    SessionMode.REMOTE -> R.string.mode_remote_title
}

private fun SessionMode.bodyRes(): Int = when (this) {
    SessionMode.SCREEN -> R.string.mode_screen_body
    SessionMode.WORKSPACE -> R.string.mode_workspace_body
    SessionMode.REMOTE -> R.string.mode_remote_body
}
