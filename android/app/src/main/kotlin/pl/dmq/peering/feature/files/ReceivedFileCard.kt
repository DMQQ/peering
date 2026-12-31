package pl.dmq.peering.feature.files

import android.os.Build
import android.view.HapticFeedbackConstants
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Folder
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import pl.dmq.peering.R
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.PillShape

/** A file the computer sent, at the top of whatever screen is showing. Nothing is fetched until Save. */
@Composable
fun ReceivedFileCard(ui: ReceivedFileUi, hostName: String?, progress: String?, presenter: ReceivedFilePresenter, modifier: Modifier = Modifier) {
    val shape = MaterialTheme.shapes.large
    val view = LocalView.current
    // The success tick arrived with Android 11; before it the long press one stands in.
    val tick = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) HapticFeedbackConstants.CONFIRM else HapticFeedbackConstants.LONG_PRESS
    LaunchedEffect(ui.offer.id) { view.performHapticFeedback(tick) }
    Column(
        modifier
            .fillMaxWidth()
            .shadow(20.dp, shape)
            .background(PeeringColors.backdrop.copy(alpha = 0.97f), shape)
            .border(1.dp, PeeringColors.ink.copy(alpha = 0.14f), shape)
            .padding(10.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Header(ui, hostName, progress)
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
private fun Header(ui: ReceivedFileUi, hostName: String?, progress: String?) {
    val offer = ui.offer
    val computer = hostName ?: stringResource(R.string.received_your_mac)
    Row(horizontalArrangement = Arrangement.spacedBy(11.dp), verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.size(38.dp).background(PeeringColors.ink.copy(alpha = 0.1f), CircleShape), contentAlignment = Alignment.Center) {
            Icon(if (offer.isFolder) Icons.Filled.Folder else AppIcons.file, contentDescription = null, tint = PeeringColors.ink, modifier = Modifier.size(17.dp))
        }
        Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(
                stringResource(if (offer.isFolder) R.string.received_folder_title else R.string.received_file_title, computer),
                style = PeeringText.subheadlineSemibold.copy(fontSize = 14.5.sp),
                color = PeeringColors.ink,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            Text(
                detail(ui, progress),
                style = PeeringText.footnote.copy(fontSize = 12.5.sp),
                color = if (ui.stage is ReceivedFileStage.Failed) PeeringColors.danger else PeeringColors.ink.copy(alpha = 0.6f),
                maxLines = 3,
            )
            // The toast that says this for other transfers leaves a saved offer's download to this card.
            if (ui.stage == ReceivedFileStage.Fetching) {
                Text(stringResource(R.string.files_keep_open), style = PeeringText.footnote.copy(fontSize = 12.5.sp), color = PeeringColors.ink.copy(alpha = 0.6f))
            }
        }
    }
}

@Composable
private fun detail(ui: ReceivedFileUi, progress: String?): String {
    val offer = ui.offer
    return when (val stage = ui.stage) {
        ReceivedFileStage.Offered -> offer.byteCount?.let { stringResource(R.string.received_detail_size, offer.name, fileSizeLabel(it)) }
            ?: stringResource(R.string.received_detail_folder, offer.name)
        ReceivedFileStage.Fetching -> progress ?: stringResource(R.string.received_fetching, offer.name)
        is ReceivedFileStage.Failed -> stage.reason ?: stringResource(R.string.received_failed)
        ReceivedFileStage.Saved -> stringResource(R.string.received_saved, offer.name)
    }
}

@Composable
private fun RowScope.CardButton(label: Int, filled: Boolean, onClick: () -> Unit) {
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
