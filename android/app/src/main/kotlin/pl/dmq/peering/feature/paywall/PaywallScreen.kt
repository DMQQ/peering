package pl.dmq.peering.feature.paywall

import androidx.compose.animation.Crossfade
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.billing.BillingUnavailable
import pl.dmq.peering.ui.kit.PeeringSpinner
import pl.dmq.peering.ui.kit.QuietButton
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.peeringBackdrop

private val HeroMinimum = 220.dp

/**
 * The plans (PaywallView.swift). The page is fixed where it fits, the photograph giving up height; the buy bar is pinned
 * under it. A purchase or a restore that lands turns it into the thank you page. [isTourPage] is the last page of the tour.
 */
@Composable
fun PaywallScreen(
    presenter: PaywallPresenter,
    reason: PaywallReason,
    onDismiss: () -> Unit,
    modifier: Modifier = Modifier,
    isTourPage: Boolean = false,
) {
    val ui by presenter.ui.collectAsState()
    val bought = ui.purchase == PurchaseState.PURCHASED || ui.restore == RestoreState.RESTORED
    Crossfade(bought, modifier.fillMaxSize().peeringBackdrop(), label = "paywall") { done ->
        if (done) {
            ThankYouPage(onDismiss)
        } else {
            Column(Modifier.fillMaxSize()) {
                BoxWithConstraints(Modifier.weight(1f)) {
                    PaywallPage(ui, presenter, reason, isTourPage, maxHeight)
                }
                PaywallBar(ui, presenter)
            }
        }
    }
}

@Composable
private fun PaywallPage(
    ui: PaywallUi,
    presenter: PaywallPresenter,
    reason: PaywallReason,
    isTourPage: Boolean,
    viewport: Dp,
) {
    // The title sits up in the fade under a sheet, and below the card on a tour page.
    val lift = if (isTourPage) (-18).dp else 48.dp
    Layout(
        modifier = Modifier.verticalScroll(rememberScrollState()),
        content = {
            PaywallHero(isTourPage)
            Column(Modifier.padding(start = 20.dp, end = 20.dp, bottom = 8.dp), verticalArrangement = Arrangement.spacedBy(20.dp)) {
                PaywallHeading(reason, ui.freeTrialDays)
                Plans(ui, presenter)
                PaywallBenefits()
                FailureNote(ui)
            }
        },
    ) { measurables, constraints ->
        val body = measurables[1].measure(constraints.copy(minHeight = 0, maxHeight = Constraints.Infinity))
        val heroHeight = maxOf(HeroMinimum.roundToPx(), viewport.roundToPx() - body.height + lift.roundToPx())
        val hero = measurables[0].measure(Constraints.fixed(constraints.maxWidth, heroHeight))
        val bodyTop = heroHeight - lift.roundToPx()
        layout(constraints.maxWidth, bodyTop + body.height) {
            hero.place(0, 0)
            body.place(0, bodyTop)
        }
    }
}

@Composable
private fun Plans(ui: PaywallUi, presenter: PaywallPresenter) {
    when {
        ui.loading -> Row(Modifier.fillMaxWidth().padding(vertical = 32.dp), horizontalArrangement = Arrangement.Center) {
            PeeringSpinner(color = PeeringColors.ink)
        }
        ui.products.isEmpty() -> Unavailable(ui.unavailable, presenter::load)
        else -> PaywallPlanCards(ui.products, ui.selected, presenter::select)
    }
}

@Composable
private fun Unavailable(reason: BillingUnavailable?, onRetry: () -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Text(stringResource(R.string.paywall_prices_unavailable), style = PeeringText.subheadlineSemibold, color = PeeringColors.ink)
        Text(
            stringResource(reason?.explanationRes() ?: R.string.paywall_unavailable_body),
            style = PeeringText.caption,
            color = PeeringColors.muted,
        )
        QuietButton(onClick = onRetry) { Text(stringResource(R.string.paywall_try_again), style = PeeringText.footnoteMedium) }
    }
}

@Composable
private fun FailureNote(ui: PaywallUi) {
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
        modifier = Modifier.fillMaxWidth().padding(horizontal = 4.dp),
    )
}
