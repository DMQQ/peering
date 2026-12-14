package pl.dmq.peering.feature.remote

import androidx.compose.runtime.Composable
import androidx.compose.runtime.compositionLocalOf

/** The file picker the dock's Get file opens, given a way to close it; null while the computer has no files to offer. */
internal val LocalFilesPanel = compositionLocalOf<(@Composable (onClose: () -> Unit) -> Unit)?> { null }
