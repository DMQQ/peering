package pl.dmq.peering.feature.agents.guard

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import java.text.DecimalFormat
import java.text.DecimalFormatSymbols
import pl.dmq.peering.R
import pl.dmq.peering.feature.agents.AgentsPort
import pl.dmq.peering.session.agent.guard.AgentSpendingGuard
import pl.dmq.peering.ui.kit.PeeringSheet
import pl.dmq.peering.ui.kit.PeeringTextField
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.wire.AgentSpendingCap

/** One chat's cost and context caps. */
@Composable
fun SpendingCapSheet(port: AgentsPort, sessionID: String, onDismiss: () -> Unit) {
    val current = remember(sessionID) { port.caps.value[sessionID] }
    val separator = remember { DecimalFormatSymbols.getInstance().decimalSeparator }
    var cost by remember { mutableStateOf(current?.costUSD?.let { DecimalFormat("0.##").format(it) }.orEmpty()) }
    var percent by remember { mutableStateOf(current?.contextPercent?.toString().orEmpty()) }
    fun finish(cap: AgentSpendingCap?) {
        port.setSpendingCap(sessionID, cap)
        onDismiss()
    }
    PeeringSheet(onDismiss = onDismiss, title = stringResource(R.string.agents_cap_title), scrollable = true) {
        Column(Modifier.padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
            CapField(stringResource(R.string.agents_cap_cost_header), cost, KeyboardType.Decimal) { cost = it }
            CapField(stringResource(R.string.agents_cap_context_header), percent, KeyboardType.Number) { percent = it }
            Text(stringResource(R.string.agents_cap_footer), style = PeeringText.footnote, color = PeeringColors.muted)
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                if (current != null) {
                    TextButton(onClick = { finish(null) }) { Text(stringResource(R.string.agents_cap_remove), color = PeeringColors.danger) }
                }
                Spacer(Modifier.weight(1f))
                TextButton(onClick = onDismiss) { Text(stringResource(R.string.agents_cancel), color = PeeringColors.accent) }
                TextButton(onClick = {
                    val cap = AgentSpendingCap(AgentSpendingGuard.parsedCost(cost, separator), AgentSpendingGuard.parsedPercent(percent))
                    finish(cap.takeUnless { it.isEmpty })
                }) { Text(stringResource(R.string.agents_rename_save), color = PeeringColors.accent) }
            }
        }
    }
}

@Composable
private fun CapField(header: String, value: String, keyboard: KeyboardType, onChange: (String) -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Text(header, style = PeeringText.footnote, color = PeeringColors.muted)
        PeeringTextField(value, onChange, label = stringResource(R.string.agents_cap_none), modifier = Modifier.fillMaxWidth(), keyboardOptions = KeyboardOptions(keyboardType = keyboard))
    }
}
