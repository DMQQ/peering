package pl.dmq.peering.feature.paywall

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.ui.kit.WelcomePrimaryButton
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.PhotoCardShape

/** What a purchase ends on (ThankYouView.swift). */
@Composable
internal fun ThankYouPage(onDone: () -> Unit) {
    Column(Modifier.fillMaxSize(), horizontalAlignment = Alignment.CenterHorizontally) {
        Column(
            Modifier.weight(1f).verticalScroll(rememberScrollState()).widthIn(max = 460.dp).padding(bottom = 16.dp),
            verticalArrangement = Arrangement.spacedBy(20.dp),
        ) {
            Photo()
            Column(Modifier.padding(horizontal = 24.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                val pro = stringResource(R.string.plan_pro)
                Text(
                    stringResource(R.string.gate_you_are_on, pro),
                    style = PeeringText.display(size = 34f, tracking = -1.2f),
                    color = PeeringColors.ink,
                    modifier = Modifier.semantics { heading() },
                )
                Text(stringResource(R.string.plan_pro_note), style = PeeringText.subheadline, color = PeeringColors.muted)
            }
            PaywallBenefits(Modifier.padding(horizontal = 24.dp))
        }
        Column(
            Modifier.widthIn(max = 460.dp).windowInsetsPadding(WindowInsets.navigationBars).padding(horizontal = 24.dp, vertical = 12.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(14.dp),
        ) {
            WelcomePrimaryButton(stringResource(R.string.gate_start_using), onDone)
            Text(stringResource(R.string.gate_questions), style = PeeringText.caption2, color = PeeringColors.tertiary)
        }
    }
}

@Composable
private fun Photo() {
    val scale = remember { Animatable(1.12f) }
    LaunchedEffect(Unit) { scale.animateTo(1f, tween(1200, easing = CubicBezierEasing(0.22f, 1f, 0.36f, 1f))) }
    Box(Modifier.fillMaxWidth().height(430.dp)) {
        Image(
            painterResource(R.drawable.onboarding_desk),
            null,
            Modifier
                .fillMaxSize()
                .clip(PhotoCardShape)
                .graphicsLayer {
                    scaleX = scale.value
                    scaleY = scale.value
                },
            contentScale = ContentScale.Crop,
        )
        Icon(
            Icons.Filled.CheckCircle,
            null,
            tint = PeeringColors.accent,
            modifier = Modifier.align(Alignment.BottomEnd).padding(20.dp).size(48.dp),
        )
    }
}
