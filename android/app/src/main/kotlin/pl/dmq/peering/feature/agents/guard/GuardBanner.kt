package pl.dmq.peering.feature.agents.guard

import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import java.text.NumberFormat
import java.util.Currency
import pl.dmq.peering.R
import pl.dmq.peering.background.LimitWarningNotice
import pl.dmq.peering.feature.agents.AgentIcons
import pl.dmq.peering.feature.agents.AgentsPort
import pl.dmq.peering.session.agent.AgentChatSession
import pl.dmq.peering.session.agent.guard.AgentLimitWarning
import pl.dmq.peering.session.agent.guard.AgentSpendingGuard
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.theme.peeringShapes
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText

/** A passed cap, with what is being held for it, and the warning before the five-hour limit runs out. */
@Composable
fun GuardBanner(port: AgentsPort, session: AgentChatSession) {
    val caps by port.caps.collectAsState()
    val dismissed by port.dismissedWarnings.collectAsState()
    val usage = session.info.usage
    val overrun = AgentSpendingGuard.overrun(caps[session.id], usage)
    val warning = AgentLimitWarning.current(usage?.limits.orEmpty())?.takeIf { it.key !in dismissed }
    if (overrun == null && warning == null) return
    val context = LocalContext.current
    Column(Modifier.fillMaxWidth().padding(bottom = 8.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        if (overrun != null) {
            val waiting = session.queue.size
            BannerRow(
                AgentIcons.usage,
                capSentence(overrun),
                if (waiting > 0) stringResource(R.string.agents_cap_held, waiting) else stringResource(R.string.agents_cap_queue_waits),
            ) {
                if (waiting > 0) {
                    TextButton(onClick = { port.releaseHeld(session.id) }) {
                        Text(stringResource(R.string.agents_cap_send_next), style = PeeringText.footnote.copy(fontSize = 13.sp), color = PeeringColors.accent)
                    }
                }
            }
        }
        if (warning != null) {
            BannerRow(AgentIcons.hourglass, LimitWarningNotice.title(context, warning), LimitWarningNotice.body(context, warning)) {
                IconButton(onClick = { port.dismissWarning(warning.key) }, modifier = Modifier.size(28.dp)) {
                    Icon(AppIcons.close, contentDescription = stringResource(R.string.agents_dismiss), tint = PeeringColors.ink.copy(alpha = 0.55f), modifier = Modifier.size(14.dp))
                }
            }
        }
    }
}

@Composable
private fun capSentence(overrun: AgentSpendingGuard.Overrun): String = when (overrun) {
    is AgentSpendingGuard.Overrun.Cost -> stringResource(R.string.agents_cap_cost_over, dollars(overrun.spentUSD), dollars(overrun.capUSD))
    is AgentSpendingGuard.Overrun.Context -> stringResource(R.string.agents_cap_context_over, overrun.percent, overrun.capPercent)
}

private fun dollars(amount: Double): String =
    NumberFormat.getCurrencyInstance().apply { currency = Currency.getInstance("USD") }.format(amount)

@Composable
private fun BannerRow(icon: ImageVector, title: String, detail: String, action: @Composable () -> Unit) {
    val shape = peeringShapes.extraSmall
    Row(
        Modifier.fillMaxWidth().border(1.dp, PeeringColors.ink.copy(alpha = 0.16f), shape).padding(horizontal = 12.dp, vertical = 9.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Icon(icon, contentDescription = null, tint = PeeringColors.caution, modifier = Modifier.size(14.dp))
        Column(Modifier.weight(1f)) {
            Text(title, style = PeeringText.footnote.copy(fontSize = 12.5.sp), color = PeeringColors.ink.copy(alpha = 0.85f))
            Text(detail, style = PeeringText.footnote.copy(fontSize = 12.5.sp), color = PeeringColors.ink.copy(alpha = 0.55f))
        }
        action()
    }
}
