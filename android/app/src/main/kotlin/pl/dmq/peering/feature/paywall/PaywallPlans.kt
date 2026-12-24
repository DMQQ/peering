package pl.dmq.peering.feature.paywall

import androidx.compose.animation.animateColorAsState
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.outlined.Circle
import androidx.compose.material.icons.outlined.Folder
import androidx.compose.material.icons.outlined.Language
import androidx.compose.material.icons.outlined.Lock
import androidx.compose.material.icons.outlined.Terminal
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.ui.kit.pressable
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.PlanCardShape

/** Pro monthly and Lifetime as two filled cards; the chosen one takes the blue (PlanOfferList.swift). */
@Composable
internal fun PaywallPlanCards(products: List<PaywallProduct>, selected: PlanOffer?, onChoose: (PlanOffer) -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        products.sortedBy { it.offer }.forEach { product ->
            val monthly = product.offer == PlanOffer.MONTHLY
            val trialDays = product.freeTrialDays
            PlanRow(
                title = stringResource(if (monthly) R.string.plan_pro else R.string.paywall_offer_lifetime),
                detail = when {
                    !monthly -> stringResource(R.string.gate_yours_to_keep)
                    trialDays != null -> stringResource(R.string.gate_free_then_monthly, trialDays)
                    else -> stringResource(R.string.gate_per_month)
                },
                price = product.displayPrice,
                chosen = product.offer == selected,
                onClick = { onChoose(product.offer) },
            )
        }
    }
}

@Composable
private fun PlanRow(title: String, detail: String, price: String, chosen: Boolean, onClick: () -> Unit) {
    val tone by animateColorAsState(
        if (chosen) PeeringColors.accent.copy(alpha = 0.22f) else PeeringColors.ink.copy(alpha = 0.07f),
        label = "planTone",
    )
    Row(
        Modifier
            .fillMaxWidth()
            .semantics { selected = chosen }
            .pressable(onClick)
            .clip(PlanCardShape)
            .background(tone)
            .padding(horizontal = 16.dp, vertical = 14.dp),
        horizontalArrangement = Arrangement.spacedBy(14.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(
            if (chosen) Icons.Filled.CheckCircle else Icons.Outlined.Circle,
            null,
            tint = if (chosen) PeeringColors.accent else PeeringColors.ink.copy(alpha = 0.3f),
            modifier = Modifier.size(22.dp),
        )
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(title, style = PeeringText.headline, color = PeeringColors.ink)
            Text(detail, style = PeeringText.footnote, color = PeeringColors.muted)
        }
        Text(price, style = PeeringText.headline, color = PeeringColors.ink)
    }
}

/** What any plan opens (PaywallBenefits.swift). */
@Composable
internal fun PaywallBenefits(modifier: Modifier = Modifier) {
    Column(modifier, verticalArrangement = Arrangement.spacedBy(14.dp)) {
        Benefit(Icons.Outlined.Language, stringResource(R.string.gate_benefit_network))
        Benefit(Icons.Outlined.Terminal, stringResource(R.string.gate_benefit_terminal))
        Benefit(Icons.Outlined.Folder, stringResource(R.string.gate_benefit_files))
        Benefit(Icons.Outlined.Lock, stringResource(R.string.gate_benefit_private))
    }
}

@Composable
private fun Benefit(icon: ImageVector, title: String) {
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(14.dp), verticalAlignment = Alignment.CenterVertically) {
        Icon(icon, null, tint = PeeringColors.accent, modifier = Modifier.width(34.dp).size(20.dp))
        Text(title, style = PeeringText.subheadline, color = PeeringColors.ink)
    }
}
