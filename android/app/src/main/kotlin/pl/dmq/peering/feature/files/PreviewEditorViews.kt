package pl.dmq.peering.feature.files

import android.text.format.DateUtils
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.isImeVisible
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText

/** A plain monospaced editor. Nothing is corrected or curled: a changed quote silently breaks a config file. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun PreviewEditorView(ui: FilePreviewUi, draft: TextDraft, presenter: FilePreviewPresenter, modifier: Modifier) {
    val focus = LocalFocusManager.current
    Column(modifier.fillMaxSize().imePadding()) {
        ui.saveFailure?.let {
            Text(
                it,
                style = PeeringText.caption,
                color = PeeringColors.caution,
                modifier = Modifier.fillMaxWidth().background(PeeringColors.caution.copy(alpha = 0.12f)).padding(horizontal = 12.dp, vertical = 8.dp),
            )
        }
        BasicTextField(
            value = draft.text,
            onValueChange = presenter::type,
            textStyle = PeeringText.footnote.copy(color = PeeringColors.ink, fontFamily = FontFamily.Monospace),
            cursorBrush = SolidColor(PeeringColors.accent),
            keyboardOptions = KeyboardOptions(
                capitalization = KeyboardCapitalization.None,
                autoCorrectEnabled = false,
                keyboardType = KeyboardType.Ascii,
            ),
            modifier = Modifier.weight(1f).fillMaxWidth().verticalScroll(rememberScrollState()).padding(12.dp),
        )
        if (WindowInsets.isImeVisible) {
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End, verticalAlignment = Alignment.CenterVertically) {
                TextButton(onClick = { focus.clearFocus() }) { Text(stringResource(R.string.files_done), color = PeeringColors.accent) }
            }
        }
    }
}

/** The size read, and when the file last changed, at the foot of the preview. */
@Composable
internal fun PreviewStatusLine(ui: FilePreviewUi) {
    val shown = ui.shownBytes ?: return
    if (ui.editing != null) return
    val total = ui.totalBytes ?: shown
    val size = if (total > shown) {
        stringResource(R.string.preview_showing_first, fileSizeLabel(shown), fileSizeLabel(total))
    } else {
        fileSizeLabel(shown)
    }
    val modified = ui.modifiedEpochMillis?.let {
        DateUtils.getRelativeTimeSpanString(it, System.currentTimeMillis(), DateUtils.MINUTE_IN_MILLIS).toString()
    }
    Text(
        listOfNotNull(size, modified).joinToString(" · "),
        style = PeeringText.caption,
        color = PeeringColors.muted,
        textAlign = TextAlign.Center,
        maxLines = 1,
        modifier = Modifier.fillMaxWidth().navigationBarsPadding().padding(horizontal = 14.dp, vertical = 8.dp),
    )
}
