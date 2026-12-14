package pl.dmq.peering.feature.remote

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.ui.kit.sessionSurface
import pl.dmq.peering.ui.theme.PanelShape
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.PillShape

/** The computer is asking for a password in a window the picture does not show; the button shows the whole display it is on. */
@Composable
fun PasswordPromptNotice(onShowWholeDisplay: () -> Unit, modifier: Modifier = Modifier) {
    Column(modifier.fillMaxWidth().sessionSurface(PanelShape).padding(14.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Text(stringResource(R.string.password_prompt_message), style = PeeringText.footnote, color = PeeringColors.ink)
        Button(
            onClick = onShowWholeDisplay,
            modifier = Modifier.fillMaxWidth().height(42.dp),
            shape = PillShape,
            colors = ButtonDefaults.buttonColors(containerColor = PeeringColors.ink, contentColor = PeeringColors.onInk),
        ) { Text(stringResource(R.string.password_prompt_show), style = PeeringText.subheadlineSemibold) }
    }
}
