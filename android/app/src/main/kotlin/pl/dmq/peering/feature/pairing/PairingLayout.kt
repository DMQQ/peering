package pl.dmq.peering.feature.pairing

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.relocation.BringIntoViewRequester
import androidx.compose.foundation.relocation.bringIntoViewRequester
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp

/** The pairing screens' shape: one column upright; sideways, the heading beside the steps, so the code is not under the fold and the keyboard. */
@Composable
fun PairingLayout(
    header: @Composable () -> Unit,
    footer: @Composable ColumnScope.() -> Unit,
    modifier: Modifier = Modifier,
    spacing: Dp = 28.dp,
    topPadding: Dp = 48.dp,
    steps: @Composable () -> Unit,
) {
    BoxWithConstraints(modifier.fillMaxSize()) {
        if (maxWidth > maxHeight && maxHeight < 500.dp) {
            Row(Modifier.fillMaxSize().padding(horizontal = 22.dp).navigationBarsPadding(), horizontalArrangement = Arrangement.spacedBy(24.dp, Alignment.CenterHorizontally)) {
                Column(Modifier.widthIn(max = 300.dp).weight(1f, fill = false).fillMaxHeight().padding(vertical = 16.dp)) {
                    header()
                    Spacer(Modifier.weight(1f))
                    footer()
                }
                Column(Modifier.widthIn(max = 460.dp).weight(1.5f, fill = false).verticalScroll(rememberScrollState()).padding(vertical = 16.dp)) { steps() }
            }
        } else {
            Column(Modifier.fillMaxSize().navigationBarsPadding(), horizontalAlignment = Alignment.CenterHorizontally) {
                Column(
                    Modifier
                        .weight(1f)
                        .widthIn(max = 460.dp)
                        .fillMaxWidth()
                        .verticalScroll(rememberScrollState())
                        .padding(horizontal = 22.dp)
                        .padding(top = topPadding, bottom = 24.dp),
                    verticalArrangement = Arrangement.spacedBy(spacing),
                ) {
                    header()
                    Column { steps() }
                }
                footer()
            }
        }
    }
}

/** Scrolls this step into view when it becomes the current one. */
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun Modifier.keptInView(isCurrent: Boolean): Modifier {
    val requester = remember { BringIntoViewRequester() }
    LaunchedEffect(isCurrent) { if (isCurrent) requester.bringIntoView() }
    return bringIntoViewRequester(requester)
}
