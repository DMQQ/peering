package pl.dmq.peering.feature.ssh

import android.provider.Settings
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.slideInVertically
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import pl.dmq.peering.ui.theme.PanelShape
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.delay
import pl.dmq.peering.R
import pl.dmq.peering.ssh.model.SshHost
import pl.dmq.peering.ssh.session.SshConnectStage
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.QuietButton
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText

private const val TYPING_MS = 500L
private const val BLINK_MS = 550L

/** The connecting screen for a server: name, a terminal that narrates the dial, one way out. */
@Composable
internal fun SshConnectingStage(host: SshHost, stage: SshConnectStage, onCancel: () -> Unit) {
    Box(Modifier.fillMaxSize().safeDrawingPadding(), contentAlignment = Alignment.TopCenter) {
        Column(Modifier.widthIn(max = 420.dp).fillMaxSize().padding(24.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            Text(host.displayName, style = PeeringText.display(size = 34f), color = PeeringColors.ink, textAlign = TextAlign.Center)
            Text(host.detail, style = PeeringText.footnote.copy(fontFamily = FontFamily.Monospace), color = PeeringColors.muted, modifier = Modifier.padding(top = 4.dp))
            LiveTerminal("ssh ${host.detail}", stage, Modifier.weight(1f).padding(vertical = 24.dp))
            QuietButton(onCancel, Modifier.fillMaxWidth()) { Text(stringResource(R.string.ssh_cancel)) }
        }
    }
}

/** Types the ssh command, then prints a line for each step of the dial as it is really reached. */
@Composable
private fun LiveTerminal(command: String, stage: SshConnectStage, modifier: Modifier = Modifier) {
    val context = LocalContext.current
    val still = remember(context) { Settings.Global.getFloat(context.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f }
    var typed by remember(command) { mutableIntStateOf(if (still) command.length else 0) }
    // However long the address, the command is in within about half a second: the dial does not wait for it.
    LaunchedEffect(command) {
        while (typed < command.length) {
            delay(TYPING_MS / command.length.coerceAtLeast(1))
            typed += 1
        }
    }
    val lit by produceState(true, still) {
        while (!still) {
            delay(BLINK_MS)
            value = !value
        }
    }
    val mono = PeeringText.subheadline.copy(fontFamily = FontFamily.Monospace, fontSize = 15.sp)
    Column(
        modifier.fillMaxWidth().background(Color.Black.copy(alpha = 0.6f), PanelShape).padding(18.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            repeat(3) { Box(Modifier.size(9.dp).background(Color.White.copy(alpha = 0.18f), CircleShape)) }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
            Text("$", style = mono, color = PeeringColors.muted)
            Text(command.take(typed), style = mono, color = PeeringColors.ink, modifier = Modifier.weight(1f, fill = false))
            if (typed < command.length) Caret(lit)
        }
        SshConnectStage.entries.forEach { step ->
            AnimatedVisibility(typed >= command.length && step <= stage, enter = fadeIn() + slideInVertically { it / 3 }) {
                StepLine(step, done = step < stage, lit = lit)
            }
        }
    }
}

@Composable
private fun StepLine(step: SshConnectStage, done: Boolean, lit: Boolean) {
    val title = when (step) {
        SshConnectStage.REACHING -> R.string.terminal_step_reaching
        SshConnectStage.SIGNING_IN -> R.string.terminal_step_signing_in
        SshConnectStage.OPENING_SHELL -> R.string.terminal_step_opening
    }
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(
            stringResource(title),
            style = PeeringText.subheadline.copy(fontFamily = FontFamily.Monospace),
            color = if (done) PeeringColors.muted else PeeringColors.ink,
        )
        if (done) {
            Icon(AppIcons.check, stringResource(R.string.terminal_key_done), tint = PeeringColors.added, modifier = Modifier.size(14.dp))
        } else {
            Caret(lit)
        }
    }
}

@Composable
private fun Caret(lit: Boolean) {
    Box(Modifier.size(width = 9.dp, height = 18.dp).background(if (lit) PeeringColors.ink.copy(alpha = 0.7f) else Color.Transparent))
}
