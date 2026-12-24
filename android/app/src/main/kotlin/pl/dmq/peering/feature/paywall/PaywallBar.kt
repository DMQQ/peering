package pl.dmq.peering.feature.paywall

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.ui.kit.WelcomePrimaryButton
import pl.dmq.peering.ui.kit.tappable
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText

private const val PRIVACY_URL = "https://getpeering.app/privacy"
private const val TERMS_URL = "https://getpeering.app/terms"

/** The renewal line, the buy button and the three links, pinned under the page. */
@Composable
internal fun PaywallBar(ui: PaywallUi, presenter: PaywallPresenter) {
    val uri = LocalUriHandler.current
    Column(
        Modifier
            .fillMaxWidth()
            .background(PeeringColors.backdrop)
            .windowInsetsPadding(WindowInsets.navigationBars)
            .padding(start = 20.dp, end = 20.dp, top = 10.dp, bottom = 12.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        ui.products.firstOrNull { it.offer == ui.selected }?.let { BuyButton(it, ui, presenter::buy) }
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(18.dp, Alignment.CenterHorizontally)) {
            BarLink(stringResource(R.string.paywall_restore), enabled = ui.restore != RestoreState.RESTORING, onClick = presenter::restore)
            BarLink(stringResource(R.string.tour_privacy)) { uri.openUri(PRIVACY_URL) }
            BarLink(stringResource(R.string.tour_terms)) { uri.openUri(TERMS_URL) }
        }
    }
}

@Composable
private fun BuyButton(product: PaywallProduct, ui: PaywallUi, onBuy: () -> Unit) {
    Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Text(renewalLine(product).resolve(), style = PeeringText.footnoteMedium, color = PeeringColors.ink, textAlign = TextAlign.Center)
        val purchasing = ui.purchase == PurchaseState.PURCHASING
        WelcomePrimaryButton(
            title = if (purchasing) stringResource(R.string.gate_contacting) else buyTitle(product).resolve(),
            onClick = onBuy,
            enabled = ui.canBuy,
        )
        if (ui.purchase == PurchaseState.AWAITING_APPROVAL) {
            Text(stringResource(R.string.paywall_purchase_pending), style = PeeringText.caption, color = PeeringColors.muted)
        }
    }
}

@Composable
private fun BarLink(title: String, enabled: Boolean = true, onClick: () -> Unit) {
    Text(
        title,
        style = PeeringText.caption2,
        color = PeeringColors.muted,
        modifier = Modifier.tappable(onClick, enabled = enabled).padding(vertical = 4.dp),
    )
}
