package pl.dmq.peering.feature.stage

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.session.recovery.ConnectChecklist
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.PillShape
import pl.dmq.peering.ui.theme.StageCardShape

/** What the stage says when the attempt is slow or has failed. A failure carries the one action that dismisses it. */
internal data class ConnectingNotice(val text: String, val isFailure: Boolean, val actionTitle: String? = null, val action: (() -> Unit)? = null)

/**
 * The Mac's own wallpaper with its name over it while the session loads. A Mac that has never sent one gets the dark
 * stage. [step] is the list's position and [flash] a brief light across the Mac's screen the moment the session is up.
 */
@Composable
internal fun ConnectingSequence(
    step: Int,
    hostName: String?,
    wallpaper: ImageBitmap?,
    notice: ConnectingNotice?,
    flash: Float,
    onDisconnect: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val finishing = step >= 3
    val failed = notice?.isFailure == true
    val dim by animateFloatAsState(if (finishing) 0f else 0.3f, tween(300), label = "stageDim")
    Box(modifier.fillMaxSize().background(PeeringColors.onInk).consumeTouches()) {
        MacStage(wallpaper, screenDim = dim, flash = flash) {
            if (failed && !finishing) ConnectingFailureMark() else ConnectProgressMark(step, finishing)
        }
        LinkStageText(
            title = hostName ?: stringResource(R.string.connecting_your_mac),
            detail = notice?.takeUnless { it.isFailure }?.text ?: " ",
            buttons = {
                if (ConnectingCover.offersDisconnect(failed, finishing = false)) {
                    ConnectingDisconnectButton(onDisconnect, Modifier.alpha(if (finishing) 0f else 1f), enabled = !finishing)
                }
            },
            steps = { if (failed) FailureCard(notice) else ConnectingSteps(step) },
        )
    }
}

@Composable
private fun ConnectingSteps(step: Int) {
    val rows = ConnectChecklist(step).rows.map { row ->
        ChecklistRow(
            stringResource(
                when (row.step) {
                    ConnectChecklist.Step.ReachHost -> R.string.connecting_reaching
                    ConnectChecklist.Step.Secure -> R.string.connecting_securing
                    ConnectChecklist.Step.Picture -> R.string.reconnect_step_resume
                },
            ),
            row.state,
        )
    }
    StepChecklist(rows, capacity = 3)
}

/** The reason in plain type beside a small mark, and a quiet way out: the message is the content, so the button is not the loudest thing on the screen. */
@Composable
private fun FailureCard(notice: ConnectingNotice) {
    Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(14.dp)) {
        Row(
            // Darkened under the card's tone so the words stay legible over any wallpaper.
            Modifier.background(PeeringColors.onInk.copy(alpha = 0.55f), StageCardShape).background(PeeringColors.surface, StageCardShape).padding(16.dp),
            horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Icon(AppIcons.warning, contentDescription = null, tint = PeeringColors.caution)
            Text(notice.text, style = PeeringText.subheadline, color = PeeringColors.ink, modifier = Modifier.weight(1f))
        }
        if (notice.action != null && notice.actionTitle != null) {
            Button(
                onClick = notice.action,
                modifier = Modifier.height(44.dp),
                shape = PillShape,
                colors = ButtonDefaults.buttonColors(containerColor = PeeringColors.ink.copy(alpha = 0.14f), contentColor = PeeringColors.ink),
            ) { Text(notice.actionTitle, style = PeeringText.subheadlineSemibold, modifier = Modifier.padding(horizontal = 4.dp)) }
        }
    }
}
