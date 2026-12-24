package pl.dmq.peering.feature.terminal

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.style.TextAlign
import pl.dmq.peering.ui.theme.displayFamily
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import kotlinx.coroutines.delay
import pl.dmq.peering.ui.theme.PeeringText
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import pl.dmq.peering.R
import pl.dmq.peering.ui.kit.PeeringSpinner
import pl.dmq.peering.ui.kit.loadingFade
import pl.dmq.peering.ui.theme.PeeringColors


/** No list yet: the computer has not answered. */
@Composable
fun TerminalLoading(waitingForConnection: Boolean, modifier: Modifier = Modifier) {
    Box(modifier.fillMaxSize().loadingFade(), contentAlignment = Alignment.Center) {
        Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(12.dp)) {
            PeeringSpinner()
            Text(
                stringResource(if (waitingForConnection) R.string.terminal_reconnecting else R.string.terminal_loading),
                style = MaterialTheme.typography.bodyMedium,
                color = PeeringColors.muted,
            )
        }
    }
}

/** A window with a command waiting in it, then the name and what a terminal here is. */
@Composable
fun TerminalEmptyBlock(modifier: Modifier = Modifier) {
    Column(modifier.padding(top = 14.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(22.dp)) {
        EmptyWindow()
        Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Text(
                stringResource(R.string.terminal_empty_title),
                color = PeeringColors.ink,
                fontFamily = displayFamily,
                fontSize = 24.sp,
                letterSpacing = (-0.6).sp,
            )
            Text(
                stringResource(R.string.terminal_empty_body),
                modifier = Modifier.padding(horizontal = 10.dp),
                style = MaterialTheme.typography.bodySmall,
                color = PeeringColors.muted,
                textAlign = TextAlign.Center,
            )
        }
    }
}

@Composable
private fun EmptyWindow() {
    TerminalWindowFrame {
        TerminalWindowTitle(38.dp) { TerminalWindowDots() }
        TerminalWindowBody(Modifier.height(74.dp), horizontal = 16.dp, vertical = 16.dp, contentMinHeight = 0.dp) {
            Row(verticalAlignment = Alignment.Top) {
                Text("swift test", color = Color.White.copy(alpha = 0.85f), fontSize = 14.sp, fontFamily = FontFamily.Monospace)
                Spacer(Modifier.width(2.dp))
                Box(Modifier.padding(top = 2.dp).size(width = 8.dp, height = 16.dp).background(Color.White.copy(alpha = 0.85f)))
            }
        }
    }
}

/** A prompt, its caret and what is being waited for, so a shell still starting cannot be mistaken for a dead one. */
@Composable
fun TerminalStarting(title: String, modifier: Modifier = Modifier) {
    val tick by produceState(0) {
        while (true) {
            delay(TICK_MS)
            value += 1
        }
    }
    val caretLit = tick * TICK_MS % CARET_PERIOD_MS < CARET_LIT_MS
    Box(modifier.fillMaxSize().semantics(mergeDescendants = true) { contentDescription = title }, contentAlignment = Alignment.Center) {
        Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(13.dp)) {
            Row(horizontalArrangement = Arrangement.spacedBy(7.dp), verticalAlignment = Alignment.CenterVertically) {
                Text("❯", color = PeeringColors.accent, fontSize = 13.sp, fontFamily = FontFamily.Monospace)
                Box(Modifier.size(width = 9.dp, height = 16.dp).background(if (caretLit) Color.White else Color.Transparent))
            }
            val dots = tick * TICK_MS / DOT_MS % 3 + 1
            Text(title + ".".repeat(dots.toInt()), color = PeeringColors.muted, fontSize = 13.sp, fontFamily = FontFamily.Monospace)
        }
    }
}

private const val TICK_MS = 100L
private const val CARET_PERIOD_MS = 1_000L
private const val CARET_LIT_MS = 620L
private const val DOT_MS = 400L

/** The shell this screen was showing is gone and there is no other. */
@Composable
fun TerminalEnded(modifier: Modifier = Modifier) {
    Column(
        modifier.fillMaxSize().padding(horizontal = 24.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(6.dp, Alignment.CenterVertically),
    ) {
        Text(stringResource(R.string.terminal_ended_title), style = PeeringText.subheadlineMedium, color = PeeringColors.ink)
        Text(stringResource(R.string.terminal_ended_body), style = PeeringText.footnote, color = PeeringColors.muted, textAlign = TextAlign.Center)
    }
}

/** A shell that stopped without printing anything. */
@Composable
fun TerminalNothingPrinted(modifier: Modifier = Modifier) {
    Box(modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
        Text(stringResource(R.string.terminal_nothing_printed), color = PeeringColors.muted, fontSize = 13.sp, fontFamily = FontFamily.Monospace)
    }
}
