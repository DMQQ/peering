package pl.dmq.peering.feature.files

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.ui.kit.sessionSurface
import pl.dmq.peering.ui.theme.PanelShape
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.PillShape

/** A file the computer sent, at the top of the session screen. Nothing is fetched until Save. */
@Composable
fun ReceivedFileCard(ui: ReceivedFileUi, hostName: String?, presenter: ReceivedFilePresenter, modifier: Modifier = Modifier) {
    val offer = ui.offer
    val computer = hostName ?: stringResource(R.string.remote_computer_fallback)
    Column(modifier.fillMaxWidth().sessionSurface(PanelShape).padding(14.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Text(
            stringResource(if (offer.isFolder) R.string.received_folder_title else R.string.received_file_title, computer),
            style = PeeringText.subheadlineSemibold,
            color = PeeringColors.ink,
            maxLines = 1,
        )
        Text(detail(ui), style = PeeringText.footnote, color = if (ui.stage is ReceivedFileStage.Failed) PeeringColors.danger else PeeringColors.muted, maxLines = 3)
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            when (ui.stage) {
                ReceivedFileStage.Offered -> {
                    CardButton(R.string.received_not_now, filled = false, onClick = presenter::decline)
                    CardButton(R.string.received_save, filled = true, onClick = presenter::save)
                }
                ReceivedFileStage.Fetching -> CardButton(R.string.preview_cancel, filled = false, onClick = presenter::decline)
                is ReceivedFileStage.Failed -> {
                    CardButton(R.string.received_close, filled = false, onClick = presenter::finish)
                    CardButton(R.string.received_try_again, filled = true, onClick = presenter::save)
                }
                ReceivedFileStage.Saved -> CardButton(R.string.received_done, filled = false, onClick = presenter::finish)
            }
        }
    }
}

@Composable
private fun detail(ui: ReceivedFileUi): String {
    val offer = ui.offer
    return when (val stage = ui.stage) {
        ReceivedFileStage.Offered -> offer.byteCount?.let { stringResource(R.string.received_detail_size, offer.name, fileSizeLabel(it)) }
            ?: stringResource(R.string.received_detail_folder, offer.name)
        ReceivedFileStage.Fetching -> stringResource(R.string.received_fetching, offer.name)
        is ReceivedFileStage.Failed -> stage.reason ?: stringResource(R.string.received_failed)
        ReceivedFileStage.Saved -> stringResource(R.string.received_saved, offer.name)
    }
}

@Composable
private fun androidx.compose.foundation.layout.RowScope.CardButton(label: Int, filled: Boolean, onClick: () -> Unit) {
    Button(
        onClick = onClick,
        modifier = Modifier.weight(1f).height(42.dp),
        shape = PillShape,
        colors = ButtonDefaults.buttonColors(
            containerColor = if (filled) PeeringColors.ink else PeeringColors.ink.copy(alpha = 0.12f),
            contentColor = if (filled) PeeringColors.onInk else PeeringColors.ink,
        ),
    ) { Text(stringResource(label), style = PeeringText.subheadlineSemibold) }
}
