package pl.dmq.peering.feature.pairing

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.PeeringSheet
import pl.dmq.peering.ui.kit.PeeringTextField
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.PillShape

/** Whether the settings allow a computer on another network to be reached. */
val LocalRemoteAccess = staticCompositionLocalOf { true }

/**
 * Takes a computer's device ID typed, pasted or scanned (RemotePairingSheet.swift). An error shows only once something
 * submitted was refused. While [busy] a session is open and pairing would open a second connection.
 */
@Composable
fun HostIdEntrySheet(
    state: HostIdEntryState,
    onTextChanged: (String) -> Unit,
    onSubmit: () -> Unit,
    onScan: (() -> Unit)?,
    onDismiss: () -> Unit,
    busy: Boolean = false,
) {
    val clipboard = LocalClipboardManager.current
    val remoteAllowed = LocalRemoteAccess.current
    val canPair = state.canSubmit && !busy && remoteAllowed
    PeeringSheet(onDismiss) {
        Column(Modifier.fillMaxWidth().padding(horizontal = 24.dp).padding(bottom = 12.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Heading()
            PeeringTextField(
                value = state.text,
                onValueChange = onTextChanged,
                label = stringResource(R.string.pair_sheet_placeholder),
                modifier = Modifier.fillMaxWidth().padding(top = 12.dp),
                singleLine = false,
                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Ascii, imeAction = ImeAction.Go),
                keyboardActions = KeyboardActions(onGo = { if (canPair) onSubmit() }),
                monospaced = true,
            )
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                Fill(stringResource(R.string.pair_sheet_paste), AppIcons.copy) { clipboard.getText()?.text?.let(onTextChanged) }
                if (onScan != null) Fill(stringResource(R.string.pair_sheet_scan), AppIcons.qrScanner, onScan)
            }
            // A refusal outranks the relay notice: only one fits under the field.
            val warning = when {
                state.error != null -> state.error.messageRes()
                !remoteAllowed -> R.string.pair_sheet_remote_off
                busy -> R.string.pair_sheet_busy
                else -> null
            }
            if (warning != null) Text(stringResource(warning), style = PeeringText.footnote, color = PeeringColors.muted)
            Button(
                onClick = onSubmit,
                enabled = canPair,
                modifier = Modifier.fillMaxWidth().padding(top = 8.dp).height(50.dp),
                shape = PillShape,
                colors = ButtonDefaults.buttonColors(containerColor = PeeringColors.accent, contentColor = PeeringColors.ink),
            ) {
                Icon(AppIcons.arrowForward, null, Modifier.size(18.dp))
                Text(stringResource(R.string.pairing_entry_submit), style = PeeringText.subheadlineSemibold, modifier = Modifier.padding(start = 8.dp))
            }
        }
    }
}

@Composable
private fun Heading() {
    Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(14.dp)) {
        Box(Modifier.size(60.dp).background(PeeringColors.surface, CircleShape), contentAlignment = Alignment.Center) {
            Icon(AppIcons.globe, contentDescription = null, tint = PeeringColors.ink, modifier = Modifier.size(24.dp))
        }
        Text(stringResource(R.string.pairing_entry_heading), style = PeeringText.headline, color = PeeringColors.ink)
        Text(stringResource(R.string.pair_sheet_detail), style = PeeringText.footnote, color = PeeringColors.muted, textAlign = TextAlign.Center)
    }
}

@Composable
private fun Fill(title: String, icon: ImageVector, onClick: () -> Unit) {
    TextButton(onClick = onClick, colors = ButtonDefaults.textButtonColors(contentColor = PeeringColors.accent)) {
        Icon(icon, null, Modifier.size(16.dp))
        Text(title, style = PeeringText.subheadlineMedium, modifier = Modifier.padding(start = 6.dp))
    }
}
