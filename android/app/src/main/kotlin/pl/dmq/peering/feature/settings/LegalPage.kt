package pl.dmq.peering.feature.settings

import androidx.compose.foundation.layout.padding
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import pl.dmq.peering.ui.kit.TitleBarScreen
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.peeringBackdrop

/** One legal document as text in the app. Documents with a web page also link to it, opened outside the app. */
@Composable
fun LegalPageScreen(
    document: LegalDocument,
    onBack: () -> Unit,
    modifier: Modifier = Modifier,
) {
    TitleBarScreen(stringResource(document.labelRes()), modifier.peeringBackdrop(), onBack = onBack) {
        Text(
            text = stringResource(document.bodyRes()),
            style = MaterialTheme.typography.bodyMedium,
            color = PeeringColors.ink,
            modifier = Modifier.padding(bottom = 36.dp),
        )
    }
}
