package pl.dmq.peering.feature.files

import androidx.compose.foundation.layout.Box
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Share
import androidx.compose.material.icons.automirrored.outlined.WrapText
import androidx.compose.material.icons.outlined.AddPhotoAlternate
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.text.AnnotatedString
import kotlinx.coroutines.delay
import pl.dmq.peering.ui.kit.PeeringMenu
import pl.dmq.peering.ui.kit.PeeringMenuItem
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import pl.dmq.peering.R
import pl.dmq.peering.session.files.FilePath
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.theme.PeeringColors

/** The open file's name, with line wrapping, save to Photos and the save menu. A [floating] bar lies over the picture, so it gets a veil to stay readable. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun PreviewTopBar(ui: FilePreviewUi, presenter: FilePreviewPresenter, floating: Boolean = false) {
    TopAppBar(
        title = { Text(FilePath.name(ui.path), maxLines = 1, overflow = TextOverflow.Ellipsis) },
        navigationIcon = {
            IconButton(onClick = presenter::close) {
                Icon(AppIcons.close, contentDescription = stringResource(R.string.preview_close))
            }
        },
        actions = {
            if (ui.editing != null) {
                EditActions(ui, presenter)
                return@TopAppBar
            }
            if (ui.canEdit) {
                IconButton(onClick = presenter::edit) {
                    Icon(AppIcons.edit, contentDescription = stringResource(R.string.preview_edit))
                }
            }
            if (ui.canWrap) {
                IconButton(onClick = presenter::toggleWrap) {
                    Icon(
                        Icons.AutoMirrored.Outlined.WrapText,
                        contentDescription = stringResource(if (ui.wraps) R.string.preview_scroll else R.string.preview_wrap),
                        tint = if (ui.wraps) PeeringColors.ink else PeeringColors.accent,
                    )
                }
            }
            if (ui.canSaveToPhotos) {
                IconButton(onClick = presenter::saveToPhotos) {
                    Icon(Icons.Outlined.AddPhotoAlternate, contentDescription = stringResource(R.string.preview_save_to_photos))
                }
            }
            if (ui.canDownload) SaveMenu(ui, presenter)
        },
        colors = TopAppBarDefaults.topAppBarColors(
            containerColor = if (floating) PeeringColors.backdrop.copy(alpha = FLOATING_BAR_ALPHA) else Color.Transparent,
            titleContentColor = PeeringColors.ink,
            navigationIconContentColor = PeeringColors.ink,
            actionIconContentColor = PeeringColors.ink,
        ),
    )
}

private const val FLOATING_BAR_ALPHA = 0.6f

/** While editing, Save and Cancel sit at the top, since the keyboard covers the foot. */
@Composable
private fun EditActions(ui: FilePreviewUi, presenter: FilePreviewPresenter) {
    val canSave = ui.hasChanges && !ui.isSaving
    TextButton(onClick = presenter::cancelEdit) { Text(stringResource(R.string.files_cancel), color = PeeringColors.ink) }
    TextButton(onClick = presenter::save, enabled = canSave) {
        Text(
            stringResource(if (ui.isSaving) R.string.preview_saving else R.string.preview_save),
            color = if (canSave) PeeringColors.accent else PeeringColors.tertiary,
        )
    }
}

/** The ways to keep the open file: hand it to another app, download it to a place the person picks, or copy its text. */
@Composable
private fun SaveMenu(ui: FilePreviewUi, presenter: FilePreviewPresenter) {
    var open by remember { mutableStateOf(false) }
    var copied by remember { mutableStateOf(false) }
    val clipboard = LocalClipboardManager.current
    LaunchedEffect(copied) {
        if (!copied) return@LaunchedEffect
        delay(COPIED_MILLIS)
        copied = false
    }
    Box {
        IconButton(onClick = { open = true }) {
            Icon(if (copied) AppIcons.check else AppIcons.download, contentDescription = stringResource(if (copied) R.string.preview_copied else R.string.preview_save_menu))
        }
        PeeringMenu(expanded = open, onDismiss = { open = false }) {
            if (ui.canShare) {
                PeeringMenuItem(stringResource(R.string.preview_share), { open = false; presenter.share() }, icon = Icons.Outlined.Share)
            }
            PeeringMenuItem(stringResource(R.string.preview_save_to_device), { open = false; presenter.download() }, icon = AppIcons.download)
            if (ui.canCopy) {
                PeeringMenuItem(
                    stringResource(R.string.preview_copy_contents),
                    {
                        open = false
                        presenter.copyableText()?.let { text ->
                            clipboard.setText(AnnotatedString(text))
                            copied = true
                        }
                    },
                    icon = AppIcons.copy,
                )
            }
        }
    }
}

private const val COPIED_MILLIS = 1_500L
