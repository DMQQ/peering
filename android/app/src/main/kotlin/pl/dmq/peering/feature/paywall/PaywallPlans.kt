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
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.lerp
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

/** The state blue taken down until small white text on it passes 4.5:1, which it does not on the plain blue. */
private val chosenPlanTone = lerp(PeeringColors.accent, Color.Black, 0.36f)

/** Pro monthly and Lifetime, one card each; the chosen one is filled with the blue (PlanOfferList.swift). */
@Composable
internal fun PaywallPlanCards(products: List<PaywallProduct>, selected: PlanOffer?, onChoose: (PlanOffer) -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        products.sortedBy { it.offer }.forEach { product ->
            val monthly = product.offer == PlanOffer.MONTHLY
            PlanCard(
                name = stringResource(if (monthly) R.string.plan_pro else R.string.paywall_offer_lifetime),
                detail = if (monthly) product.freeTrialDays?.let { stringResource(R.string.gate_free_then_monthly, it) } else stringResource(R.string.gate_yours_to_keep),
                price = product.displayPrice,
                term = stringResource(if (monthly) R.string.gate_per_month else R.string.gate_one_payment_term),
                chosen = product.offer == selected,
                onClick = { onChoose(product.offer) },
            )
        }
    }
}

/** One plan: its name and price in the display face, what the price buys under each. */
@Composable
private fun PlanCard(name: String, detail: String?, price: String, term: String, chosen: Boolean, onClick: () -> Unit) {
    val tone by animateColorAsState(if (chosen) chosenPlanTone else PeeringColors.surface, label = "planTone")
    val stacks = paywallLinksEndPage()
    Column(
        Modifier
            .fillMaxWidth()
            .semantics { selected = chosen }
            .pressable(onClick)
            .clip(PlanCardShape)
            .background(tone)
            .padding(horizontal = 18.dp, vertical = 12.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Row(horizontalArrangement = Arrangement.spacedBy(14.dp), verticalAlignment = Alignment.CenterVertically) {
            Icon(
                if (chosen) Icons.Filled.CheckCircle else Icons.Outlined.Circle,
                null,
                tint = if (chosen) PeeringColors.ink else PeeringColors.ink.copy(alpha = 0.35f),
                modifier = Modifier.size(22.dp),
            )
            PlanWords(name, detail, chosen, Alignment.Start, Modifier.weight(1f))
            if (!stacks) PlanWords(price, term, chosen, Alignment.End)
        }
        if (stacks) PlanWords(price, term, chosen, Alignment.Start)
    }
}

@Composable
private fun PlanWords(title: String, note: String?, chosen: Boolean, side: Alignment.Horizontal, modifier: Modifier = Modifier) {
    Column(modifier, horizontalAlignment = side, verticalArrangement = Arrangement.spacedBy(2.dp)) {
        Text(title, style = PeeringText.display(size = 22f), color = PeeringColors.ink)
        note?.let { Text(it, style = PeeringText.footnote, color = PeeringColors.ink.copy(alpha = if (chosen) 0.88f else 0.7f)) }
    }
}

/** What any plan opens (PaywallBenefits.swift). */
@Composable
internal fun PaywallBenefits(modifier: Modifier = Modifier) {
    Column(modifier, verticalArrangement = Arrangement.spacedBy(9.dp)) {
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
