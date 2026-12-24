package pl.dmq.peering.feature.onboarding

import android.content.Intent
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.tappable
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText

/** The whole path, not the host: the host alone lands a tap further from the file. */
private const val SHOWN_ADDRESS = "getpeering.app/download"

/** Getting the computer's app: three things to do, with the address and the ways to get it there written as links. */
@Composable
internal fun OnboardingMacSteps(whyDownload: String) {
    val context = LocalContext.current
    Column(verticalArrangement = Arrangement.spacedBy(18.dp)) {
        Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
            Step(1, stringResource(R.string.tour_mac_open), showsAddress = true)
            Step(2, stringResource(R.string.tour_mac_launch))
            Step(3, stringResource(R.string.tour_mac_choose))
        }
        Box(
            Modifier.heightIn(min = 44.dp).tappable({
                val send = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, DOWNLOAD_URL)
                context.startActivity(Intent.createChooser(send, null))
            }),
            contentAlignment = Alignment.CenterStart,
        ) {
            Text(stringResource(R.string.tour_send_link), style = linkStyle(), color = PeeringColors.accent)
        }
        Why(whyDownload)
    }
}

@Composable
private fun linkStyle() = PeeringText.body.copy(fontWeight = FontWeight.SemiBold, textDecoration = TextDecoration.Underline)

@Composable
private fun Step(number: Int, words: String, showsAddress: Boolean = false) {
    val uri = LocalUriHandler.current
    Row(horizontalArrangement = Arrangement.spacedBy(14.dp)) {
        Box(Modifier.size(30.dp).clip(CircleShape).background(PeeringColors.accent), contentAlignment = Alignment.Center) {
            Text(number.toString(), style = PeeringText.subheadlineSemibold, color = PeeringColors.ink)
        }
        Column(Modifier.padding(top = 4.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(words, style = PeeringText.body.copy(fontWeight = FontWeight.SemiBold), color = PeeringColors.ink)
            if (showsAddress) {
                Text(SHOWN_ADDRESS, style = linkStyle(), color = PeeringColors.accent, modifier = Modifier.tappable({ uri.openUri(DOWNLOAD_URL) }))
            }
        }
    }
}

@Composable
private fun Why(whyDownload: String) {
    var open by rememberSaveable { mutableStateOf(false) }
    val turn by animateFloatAsState(if (open) 180f else 0f, label = "chevron")
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Row(
            Modifier.heightIn(min = 32.dp).tappable({ open = !open }),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            Text(stringResource(R.string.tour_why), style = PeeringText.footnoteMedium.copy(textDecoration = TextDecoration.Underline), color = PeeringColors.muted)
            Icon(AppIcons.expand, null, tint = PeeringColors.muted, modifier = Modifier.size(14.dp).rotate(turn))
        }
        AnimatedVisibility(open) { Text(whyDownload, style = PeeringText.footnote, color = PeeringColors.muted) }
    }
}
