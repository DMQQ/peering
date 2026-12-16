package pl.dmq.peering.feature.stage

import androidx.compose.animation.Crossfade
import androidx.compose.animation.animateContentSize
import androidx.compose.animation.core.tween
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.Spacer
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.feature.stage.ConnectingCover.Caption
import pl.dmq.peering.feature.stage.ConnectingCover.Reached
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.PillShape

/** What the stage says when the attempt is slow or has failed. A failure carries the one action that dismisses it; a slow attempt carries none, since Disconnect is already in view. */
internal data class ConnectingNotice(val text: String, val isFailure: Boolean, val actionTitle: String? = null, val action: (() -> Unit)? = null)

/**
 * The Mac's own wallpaper with its name over it while the session loads. A Mac that has never sent one gets the dark
 * stage. [flash] is a brief light across the Mac's screen the moment the session is up.
 */
@Composable
internal fun ConnectingSequence(
    reached: Reached,
    finishing: Boolean,
    hostName: String?,
    wallpaper: ImageBitmap?,
    notice: ConnectingNotice?,
    flash: Float,
    onDisconnect: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val offersDisconnect = ConnectingCover.offersDisconnect(failed = notice?.isFailure == true, finishing = finishing)
    Box(modifier.fillMaxSize().background(PeeringColors.onInk).consumeTouches()) {
        MacStage(wallpaper, screenDim = if (finishing) 0f else 0.3f, flash = flash) { StageMark(finishing, notice, wallpaper != null) }
        if (wallpaper != null) {
            Column(
                Modifier.fillMaxSize().statusBarsPadding().navigationBarsPadding().padding(start = 32.dp, end = 32.dp, top = 64.dp, bottom = MacStageLayout.BOTTOM_INSET_DP.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                Heading(hostName)
                if (notice == null) CaptionRow(ConnectingCover.caption(reached, finishing))
                Spacer(Modifier.weight(1f))
                if (notice != null) NoticeBlock(notice)
                if (offersDisconnect) ConnectingDisconnectButton(onDisconnect)
            }
        } else {
            Column(
                Modifier.fillMaxSize().navigationBarsPadding().padding(start = 32.dp, end = 32.dp, bottom = MacStageLayout.BOTTOM_INSET_DP.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(8.dp, Alignment.Bottom),
            ) {
                Box(Modifier.padding(bottom = 10.dp)) { StageMark(finishing, notice, hasWallpaper = false) }
                Heading(hostName)
                if (notice != null) NoticeBlock(notice) else CaptionRow(ConnectingCover.caption(reached, finishing))
                if (offersDisconnect) ConnectingDisconnectButton(onDisconnect, Modifier.padding(top = 10.dp))
            }
        }
    }
}

@Composable
private fun StageMark(finishing: Boolean, notice: ConnectingNotice?, hasWallpaper: Boolean) {
    when {
        finishing -> ConnectedMark()
        notice?.isFailure == true -> ConnectingFailureMark()
        hasWallpaper -> MacLoader(size = 44.dp)
        else -> MacLoader()
    }
}

@Composable
private fun Heading(hostName: String?) {
    Text(
        text = hostName ?: stringResource(R.string.connecting_your_mac),
        style = PeeringText.display(28f),
        color = PeeringColors.ink,
        maxLines = 1,
        overflow = TextOverflow.Ellipsis,
    )
}

@Composable
private fun CaptionRow(caption: Caption) {
    Crossfade(targetState = caption, animationSpec = tween(CAPTION_FADE_MS), label = "connectingCaption") { shown ->
        Text(
            text = stringResource(
                when (shown) {
                    Caption.REACHING -> R.string.connecting_reaching
                    Caption.SECURING -> R.string.connecting_securing
                    Caption.CONNECTED -> R.string.connecting_connected
                },
            ),
            style = PeeringText.footnoteMedium,
            color = PeeringColors.ink.copy(alpha = 0.85f),
        )
    }
}

@Composable
private fun NoticeBlock(notice: ConnectingNotice) {
    Column(
        Modifier.padding(top = 6.dp).animateContentSize(),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(18.dp),
    ) {
        if (notice.isFailure) {
            // A dark backing only so the message stays legible over any wallpaper.
            Text(
                text = notice.text,
                style = PeeringText.subheadlineSemibold,
                color = PeeringColors.ink,
                textAlign = TextAlign.Center,
                modifier = Modifier
                    .background(PeeringColors.onInk.copy(alpha = 0.4f), MaterialTheme.shapes.small)
                    .border(BorderStroke(1.5.dp, PeeringColors.ink.copy(alpha = 0.7f)), MaterialTheme.shapes.small)
                    .padding(16.dp),
            )
            if (notice.action != null && notice.actionTitle != null) {
                Button(
                    onClick = notice.action,
                    shape = PillShape,
                    colors = ButtonDefaults.buttonColors(containerColor = PeeringColors.accent, contentColor = PeeringColors.ink),
                ) { Text(notice.actionTitle, style = PeeringText.subheadlineSemibold) }
            }
        } else {
            Text(notice.text, style = PeeringText.subheadline, color = PeeringColors.ink.copy(alpha = 0.9f), textAlign = TextAlign.Center)
        }
    }
}

private const val CAPTION_FADE_MS = 300
