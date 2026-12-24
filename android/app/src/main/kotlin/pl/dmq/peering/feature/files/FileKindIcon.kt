package pl.dmq.peering.feature.files

import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Folder
import androidx.compose.material.icons.outlined.Code
import androidx.compose.material.icons.outlined.Description
import androidx.compose.material.icons.outlined.FolderZip
import androidx.compose.material.icons.outlined.Image
import androidx.compose.material.icons.outlined.Movie
import androidx.compose.material.icons.outlined.MusicNote
import androidx.compose.material.icons.outlined.Terminal
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import pl.dmq.peering.session.files.FileKind
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.theme.PeeringColors

internal val FileKind.icon: ImageVector
    get() = when (this) {
        FileKind.FOLDER -> Icons.Filled.Folder
        FileKind.IMAGE -> Icons.Outlined.Image
        FileKind.VIDEO -> Icons.Outlined.Movie
        FileKind.AUDIO -> Icons.Outlined.MusicNote
        FileKind.ARCHIVE -> Icons.Outlined.FolderZip
        FileKind.CODE -> Icons.Outlined.Code
        FileKind.DOCUMENT -> Icons.Outlined.Description
        FileKind.EXECUTABLE -> Icons.Outlined.Terminal
        FileKind.OTHER -> AppIcons.file
    }

/** Folders take the palette's one accent so they stand apart; every file stays in the neutral greys. */
internal val FileKind.tint: Color
    get() = if (this == FileKind.FOLDER) PeeringColors.accent else PeeringColors.ink.copy(alpha = 0.6f)
