package pl.dmq.peering.feature.files

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Search
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText

/** Why a folder that was listed shows no rows. */
@Composable
internal fun FileStateBlock(ui: FileListUi, modifier: Modifier = Modifier) {
    val message = when (ui.status) {
        FileListStatus.NO_MATCH -> stringResource(R.string.files_no_match, ui.query.trim())
        FileListStatus.FILTERED -> stringResource(R.string.files_filtered)
        FileListStatus.ALL_HIDDEN -> stringResource(R.string.files_all_hidden)
        else -> stringResource(R.string.files_folder_empty)
    }
    val detail = when {
        ui.status != FileListStatus.NO_MATCH || ui.hiddenMatches == 0 -> null
        ui.hiddenMatches == 1 -> stringResource(R.string.files_hidden_match_one)
        else -> stringResource(R.string.files_hidden_match_many, ui.hiddenMatches)
    }
    Column(
        modifier.fillMaxWidth().heightIn(min = 280.dp).padding(horizontal = 32.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(10.dp, Alignment.CenterVertically),
    ) {
        Icon(
            if (ui.status == FileListStatus.NO_MATCH) Icons.Outlined.Search else AppIcons.folder,
            contentDescription = null,
            tint = PeeringColors.tertiary,
            modifier = Modifier.size(24.dp),
        )
        Text(message, style = PeeringText.subheadline, color = PeeringColors.muted, textAlign = TextAlign.Center)
        detail?.let { Text(it, style = PeeringText.caption, color = PeeringColors.tertiary, textAlign = TextAlign.Center) }
    }
}
