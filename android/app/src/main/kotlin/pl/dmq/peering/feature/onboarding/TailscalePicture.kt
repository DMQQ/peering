package pl.dmq.peering.feature.onboarding

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.PhoneAndroid
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import pl.dmq.peering.R
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.theme.PeeringColors

/** Drawn, not a screenshot: Tailscale is not part of this app, and a picture of its screen would date. Sized from the width so it holds at any phone size in the frame. */
@Composable
internal fun TailscalePicture(modifier: Modifier = Modifier) {
    BoxWithConstraints(modifier.fillMaxSize().background(Color.Black)) {
        val width = maxWidth
        Column(
            Modifier.align(Alignment.Center).fillMaxWidth().padding(horizontal = width * 0.09f),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Device(Icons.Outlined.PhoneAndroid, stringResource(R.string.tour_tailscale_phone), width)
            Link(width)
            Device(AppIcons.computer, stringResource(R.string.tour_tailscale_computer), width)
        }
    }
}

@Composable
private fun Device(symbol: ImageVector, name: String, width: Dp) {
    fun size(fraction: Float) = (width * fraction).value.sp
    Row(
        Modifier
            .fillMaxWidth()
            .border(1.dp, Color.White.copy(alpha = 0.16f), RoundedCornerShape(width * 0.06f))
            .padding(width * 0.04f),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(
            Modifier.size(width * 0.15f).background(Color.White.copy(alpha = 0.08f), RoundedCornerShape(width * 0.035f)),
            contentAlignment = Alignment.Center,
        ) {
            Icon(symbol, null, Modifier.size(width * 0.085f), tint = PeeringColors.ink)
        }
        Spacer(Modifier.width(width * 0.04f))
        Column(Modifier.weight(1f)) {
            Text(name, style = TextStyle(fontSize = size(0.052f), fontWeight = FontWeight.SemiBold), color = PeeringColors.ink)
            Text(stringResource(R.string.tour_tailscale_signed_in), style = TextStyle(fontSize = size(0.04f)), color = Color.White.copy(alpha = 0.55f))
        }
        Box(Modifier.size(width * 0.03f).background(PeeringColors.accent, CircleShape))
    }
}

@Composable
private fun Link(width: Dp) {
    Column(Modifier.padding(vertical = width * 0.02f), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(width * 0.02f)) {
        Rule(width)
        Text(
            stringResource(R.string.tour_tailscale_free),
            style = TextStyle(fontSize = (width * 0.04f).value.sp, fontWeight = FontWeight.Medium),
            color = Color.White.copy(alpha = 0.8f),
            modifier = Modifier
                .border(1.dp, PeeringColors.accent.copy(alpha = 0.7f), CircleShape)
                .padding(horizontal = width * 0.04f, vertical = width * 0.018f),
        )
        Rule(width)
    }
}

@Composable
private fun Rule(width: Dp) {
    Box(Modifier.width(1.5.dp).height(width * 0.08f).background(Color.White.copy(alpha = 0.2f), CircleShape))
}
