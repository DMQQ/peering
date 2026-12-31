package pl.dmq.peering.feature.paywall

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.layout.wrapContentHeight
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.ui.kit.WelcomePrimaryButton
import pl.dmq.peering.ui.kit.tappable
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText

private const val PRIVACY_URL = "https://getpeering.app/privacy"
private const val TERMS_URL = "https://getpeering.app/terms"

/** From here three links in a row cannot be read, and stacked in the bar they would pin half the screen. */
private const val STACKED_TEXT_SCALE = 1.5f

/** Whether the links and the outcome end the page instead of standing in the pinned bar. */
@Composable
internal fun paywallLinksEndPage(): Boolean = LocalDensity.current.fontScale >= STACKED_TEXT_SCALE

/** What came of a try, the renewal line, the buy button and the three links, pinned under the page. */
@Composable
internal fun PaywallBar(ui: PaywallUi, presenter: PaywallPresenter) {
    val linksEndPage = paywallLinksEndPage()
    Column(
        Modifier
            .fillMaxWidth()
            .background(PeeringColors.backdrop)
            .windowInsetsPadding(WindowInsets.navigationBars)
            .padding(start = 20.dp, end = 20.dp, top = 10.dp, bottom = if (linksEndPage) 12.dp else 0.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        if (!linksEndPage) PaywallOutcome(ui)
        ui.products.firstOrNull { it.offer == ui.selected }?.let { BuyButton(it, ui, presenter::buy) }
        if (!linksEndPage) PaywallLinks(ui, presenter)
    }
}

/** What came of a purchase or a restore, over the button that was pressed. A sheet that was only closed says nothing. */
@Composable
internal fun PaywallOutcome(ui: PaywallUi) {
    val note = when {
        ui.purchase == PurchaseState.FAILED -> R.string.paywall_purchase_failed to PeeringColors.danger
        ui.restore == RestoreState.NOTHING_TO_RESTORE -> R.string.gate_no_restore to PeeringColors.muted
        ui.restore == RestoreState.FAILED -> R.string.paywall_restore_failed to PeeringColors.danger
        else -> return
    }
    Text(
        stringResource(note.first),
        style = PeeringText.caption,
        color = note.second,
        textAlign = TextAlign.Center,
        modifier = Modifier.fillMaxWidth().semantics { liveRegion = LiveRegionMode.Polite },
    )
}

/** The two links a screen selling a subscription must carry, and restoring; under each other where the text is too large for a row. */
@Composable
internal fun PaywallLinks(ui: PaywallUi, presenter: PaywallPresenter) {
    val uri = LocalUriHandler.current
    val links: @Composable () -> Unit = {
        BarLink(stringResource(R.string.paywall_restore), enabled = ui.canRestore, onClick = presenter::restore)
        BarLink(stringResource(R.string.tour_privacy)) { uri.openUri(PRIVACY_URL) }
        BarLink(stringResource(R.string.tour_terms)) { uri.openUri(TERMS_URL) }
    }
    if (paywallLinksEndPage()) {
        Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally) { links() }
    } else {
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(18.dp, Alignment.CenterHorizontally)) { links() }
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
        textAlign = TextAlign.Center,
        modifier = Modifier.tappable(onClick, enabled = enabled).heightIn(min = 48.dp).wrapContentHeight(),
    )
}
