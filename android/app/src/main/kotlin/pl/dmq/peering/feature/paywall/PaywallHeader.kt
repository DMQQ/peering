package pl.dmq.peering.feature.paywall

import androidx.annotation.StringRes
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.billing.BillingUnavailable
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.PhotoCardShape

/** How much of the free day is left, as the share of the running-low bar that stays filled. */
internal fun runningLowFraction(remainingSeconds: Long, allowanceSeconds: Long): Float =
    if (allowanceSeconds <= 0) 0f else (remainingSeconds.toFloat() / allowanceSeconds).coerceIn(0f, 1f)

/** The photograph: fading into the page under a sheet's title, a rounded card on a tour page (PaywallHero.swift). */
@Composable
internal fun PaywallHero(isCard: Boolean, modifier: Modifier = Modifier) {
    val shaped = if (isCard) {
        modifier.clip(PhotoCardShape)
    } else {
        modifier.graphicsLayer(compositingStrategy = CompositingStrategy.Offscreen).drawWithContent {
            drawContent()
            drawRect(Brush.verticalGradient(0.55f to Color.Black, 1f to Color.Transparent), blendMode = BlendMode.DstIn)
        }
    }
    Image(painterResource(R.drawable.paywall_hero), null, shaped, contentScale = ContentScale.Crop)
}

/** The reason as the title, one sentence under it, and the allowance bar when time is running low. */
@Composable
internal fun PaywallHeading(reason: PaywallReason, trialDays: Int?, modifier: Modifier = Modifier) {
    Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(paywallTitle(reason, trialDays).resolve(), style = PeeringText.display(size = 34f, tracking = -1.2f), color = PeeringColors.ink)
        Text(detailText(reason, trialDays), style = PeeringText.subheadline, color = PeeringColors.muted)
        if (reason is PaywallReason.RunningLow) RemainingMeter(runningLowFraction(reason.remainingSeconds, FREE_DAILY_RELAY_SECONDS))
    }
}

@Composable
private fun detailText(reason: PaywallReason, trialDays: Int?): String {
    val detail = paywallDetail(reason, trialDays)
    val amount = when (reason) {
        PaywallReason.Upgrade -> remainingText(RemainingLabel.of(FREE_DAILY_RELAY_SECONDS))
        is PaywallReason.RunningLow -> remainingText(RemainingLabel.of(reason.remainingSeconds))
        else -> null
    }
    return if (amount == null) detail.resolve() else detail.copy(args = listOf(amount)).resolve()
}

@Composable
private fun RemainingMeter(fraction: Float) {
    Box(Modifier.padding(top = 4.dp).fillMaxWidth().height(6.dp).clip(CircleShape).background(PeeringColors.ink.copy(alpha = 0.08f))) {
        Box(Modifier.fillMaxWidth(fraction).fillMaxHeight().background(PeeringColors.caution))
    }
}

@StringRes
internal fun BillingUnavailable.explanationRes(): Int = when (this) {
    BillingUnavailable.NotSupported -> R.string.paywall_unavailable_not_supported
    BillingUnavailable.StoreUnreachable -> R.string.paywall_unavailable_unreachable
    BillingUnavailable.NotConfigured -> R.string.paywall_unavailable_not_configured
    is BillingUnavailable.Refused -> R.string.paywall_unavailable_refused
}
