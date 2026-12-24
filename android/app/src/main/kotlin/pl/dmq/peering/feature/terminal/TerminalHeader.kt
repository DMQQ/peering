package pl.dmq.peering.feature.terminal

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.pressable
import pl.dmq.peering.ui.theme.PeeringColors

/** The one row over a shell: back, the strip of shells, and the cross while there is a shell to end. */
@Composable
internal fun TerminalHeader(onBack: () -> Unit, onEnd: (() -> Unit)?, modifier: Modifier = Modifier, strip: @Composable () -> Unit) {
    Column(modifier.fillMaxWidth().statusBarsPadding()) {
        Row(Modifier.fillMaxWidth().padding(horizontal = 8.dp), verticalAlignment = Alignment.CenterVertically) {
            HeaderButton(AppIcons.back, stringResource(R.string.terminal_header_back), PeeringColors.ink, onBack)
            Box(Modifier.weight(1f)) { strip() }
            if (onEnd != null) HeaderButton(AppIcons.close, stringResource(R.string.terminal_end), PeeringColors.danger, onEnd)
        }
        HorizontalDivider(color = Color.White.copy(alpha = 0.08f))
    }
}

@Composable
private fun HeaderButton(icon: ImageVector, label: String, tint: Color, onClick: () -> Unit) {
    val haptic = LocalHapticFeedback.current
    val press = {
        haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
        onClick()
    }
    Box(Modifier.size(44.dp).pressable(press, scale = 0.85f), contentAlignment = Alignment.Center) {
        Box(Modifier.size(40.dp).clip(CircleShape).background(PeeringColors.containerHigh), contentAlignment = Alignment.Center) {
            Icon(icon, label, tint = tint, modifier = Modifier.size(18.dp))
        }
    }
}
