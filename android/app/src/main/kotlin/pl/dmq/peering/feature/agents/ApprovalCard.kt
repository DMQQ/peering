package pl.dmq.peering.feature.agents

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.CardShape
import pl.dmq.peering.ui.theme.PeeringColors

/** As tall as a phone on its side can spare under a transcript that still has to show what is being asked about. */
private val MaxHeight = 176.dp

/** Past this the first sentence filled the card and the request scrolled out of sight. */
private const val LARGEST_TEXT = 1.6f

/** The same request standing under the transcript, where a sheet would cover the chat that explains it. [onSetAside] leaves it waiting in the chat. */
@Composable
internal fun ApprovalCard(presenter: ApprovalPresenter, onSetAside: () -> Unit) {
    val ui by presenter.ui.collectAsState()
    val density = LocalDensity.current
    // Yes or no goes beside the words, which keeps the card low. A plan or a list of choices stays under them and scrolls.
    val answersBeside = ui.showsAllowAndDeny && !ui.isPlan
    BackHandler(onBack = onSetAside)
    CompositionLocalProvider(LocalDensity provides Density(density.density, density.fontScale.coerceAtMost(LARGEST_TEXT))) {
        Row(
            Modifier
                .navigationBarsPadding()
                .imePadding()
                .padding(start = 12.dp, end = 12.dp, bottom = 8.dp)
                .fillMaxWidth()
                .clip(CardShape)
                .background(PeeringColors.accent.copy(alpha = 0.22f))
                .heightIn(max = MaxHeight)
                .padding(start = 14.dp, end = 6.dp),
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Column(
                Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(vertical = 12.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                ApprovalHeader(ui)
                ApprovalRequest(ui)
                if (!answersBeside) ApprovalAnswers(ui, presenter)
            }
            Column(Modifier.padding(top = 4.dp, bottom = 12.dp), horizontalAlignment = Alignment.End) {
                IconButton(onClick = onSetAside) {
                    Icon(AppIcons.close, contentDescription = stringResource(R.string.session_close), tint = PeeringColors.muted)
                }
                if (answersBeside) AnswersBeside(ui.enabled, presenter)
            }
        }
    }
}

@Composable
private fun AnswersBeside(enabled: Boolean, presenter: ApprovalPresenter) {
    Column(Modifier.width(124.dp).padding(end = 8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        ApprovalButton(stringResource(R.string.approval_allow), filled = true, enabled = enabled, onClick = presenter::allow, modifier = Modifier.fillMaxWidth())
        ApprovalButton(stringResource(R.string.approval_deny), filled = false, enabled = enabled, onClick = presenter::deny, modifier = Modifier.fillMaxWidth())
    }
}
