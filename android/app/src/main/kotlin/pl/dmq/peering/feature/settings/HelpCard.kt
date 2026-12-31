package pl.dmq.peering.feature.settings

import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.DeleteOutline
import androidx.compose.material.icons.outlined.IosShare
import androidx.compose.material.icons.outlined.Lightbulb
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.launch
import pl.dmq.peering.R
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.ControlLink
import pl.dmq.peering.ui.kit.ControlRow
import pl.dmq.peering.ui.kit.ControlsCard
import pl.dmq.peering.ui.kit.ControlsDivider
import pl.dmq.peering.ui.kit.PeeringAlert
import pl.dmq.peering.ui.kit.PeeringSpinner
import pl.dmq.peering.ui.kit.SessionIcons
import pl.dmq.peering.ui.kit.rowPress
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText

/** How to get going again and how to report that something is wrong. */
@Composable
internal fun HelpCard(actions: SettingsActions, state: SettingsUiState) {
    ControlsCard(stringResource(R.string.settings_help_heading)) {
        val (copied, copy) = rememberAiSetupCopy()
        ControlRow(
            stringResource(if (copied) R.string.settings_more_copied else R.string.settings_ai_setup),
            AppIcons.sparkles,
            Modifier.rowPress(copy),
        ) {
            val trailing = if (copied) AppIcons.check else AppIcons.copy
            Icon(trailing, contentDescription = null, tint = PeeringColors.muted, modifier = Modifier.size(16.dp))
        }
        ControlsDivider()
        actions.onShowIntroduction?.let {
            ControlLink(stringResource(R.string.settings_more_introduction), SessionIcons.introduction, it)
            ControlsDivider()
        }
        ControlLink(stringResource(R.string.settings_show_tips), Icons.Outlined.Lightbulb, actions.onShowTips)
        ControlsDivider()
        ControlLink(stringResource(R.string.settings_more_report), SessionIcons.mail, { actions.onReportIssue(state) }, external = true)
        ControlsDivider()
        LogRows(actions.logs, header = { actions.diagnostics(state) })
    }
}

private enum class LogNote { None, Failed, Cleared }

@Composable
internal fun LogRows(logs: LogActions, header: () -> String) {
    val scope = rememberCoroutineScope()
    var exporting by remember { mutableStateOf(false) }
    var note by remember { mutableStateOf(LogNote.None) }
    var asksToClear by rememberSaveable { mutableStateOf(false) }
    val export = {
        if (!exporting) {
            exporting = true
            scope.launch {
                note = if (logs.export(header())) LogNote.None else LogNote.Failed
                exporting = false
            }
        }
    }
    ControlRow(stringResource(R.string.settings_logs_export), Icons.Outlined.IosShare, Modifier.rowPress { export() }) {
        if (exporting) PeeringSpinner()
        if (note == LogNote.Failed) Note(R.string.settings_logs_failed)
    }
    ControlsDivider()
    ControlRow(
        stringResource(R.string.settings_logs_clear),
        Icons.Outlined.DeleteOutline,
        Modifier.rowPress { asksToClear = true },
    ) {
        if (note == LogNote.Cleared) Note(R.string.settings_logs_cleared)
    }
    if (asksToClear) {
        PeeringAlert(
            title = stringResource(R.string.settings_logs_clear_title),
            message = stringResource(R.string.settings_logs_clear_text),
            confirm = stringResource(R.string.settings_clear),
            onConfirm = {
                asksToClear = false
                note = if (logs.clear()) LogNote.Cleared else LogNote.Failed
            },
            cancel = stringResource(R.string.settings_cancel),
            onCancel = { asksToClear = false },
            destructive = true,
        )
    }
}

@Composable
private fun Note(text: Int) {
    Text(stringResource(text), style = PeeringText.captionSemibold, color = PeeringColors.muted)
}
