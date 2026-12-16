package pl.dmq.peering.feature.remote

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.ui.kit.PrimaryButton
import pl.dmq.peering.ui.kit.TonalButton
import pl.dmq.peering.ui.kit.sessionSurface
import pl.dmq.peering.ui.theme.PanelShape
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText

/**
 * The computer is asking for a password in a window the picture does not show. [onEnterPassword] opens the password
 * sheet, which types into that window; [onShowWholeDisplay] shows the whole display it is on instead.
 * [hostWords] is what that window says, as the Mac puts it, so the person knows what the password approves.
 */
@Composable
fun PasswordPromptNotice(
    onEnterPassword: () -> Unit,
    onShowWholeDisplay: () -> Unit,
    modifier: Modifier = Modifier,
    hostWords: String? = null,
) {
    Column(modifier.fillMaxWidth().sessionSurface(PanelShape).padding(14.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Text(stringResource(R.string.password_prompt_message), style = PeeringText.footnote, color = PeeringColors.ink)
        hostWords?.let { Text(it, style = PeeringText.footnote, color = PeeringColors.ink) }
        PrimaryButton(stringResource(R.string.unlock_enter_password), onEnterPassword, Modifier.height(42.dp))
        TonalButton(onShowWholeDisplay, Modifier.fillMaxWidth().height(42.dp)) {
            Text(stringResource(R.string.password_prompt_show), style = PeeringText.subheadlineSemibold)
        }
    }
}
