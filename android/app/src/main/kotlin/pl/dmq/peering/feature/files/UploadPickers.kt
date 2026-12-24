package pl.dmq.peering.feature.files

import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.DriveFolderUpload
import androidx.compose.material.icons.outlined.PhotoLibrary
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.res.stringResource
import pl.dmq.peering.R
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.PeeringMenuItem

/** The system pickers a send starts from. A folder passed to one is where the pick goes; null is the folder on screen. */
internal class UploadPickers(
    val files: (into: String?) -> Unit,
    val photos: (into: String?) -> Unit,
    val folder: (into: String?) -> Unit,
)

@Composable
internal fun rememberUploadPickers(list: FileListPresenter): UploadPickers {
    // Saved, since the activity can be recreated while a picker is up.
    var target by rememberSaveable { mutableStateOf<String?>(null) }
    val files = rememberLauncherForActivityResult(ActivityResultContracts.OpenMultipleDocuments()) { uris ->
        list.upload(uris.map { it.toString() }, target)
    }
    val photos = rememberLauncherForActivityResult(ActivityResultContracts.PickMultipleVisualMedia()) { uris ->
        list.upload(uris.map { it.toString() }, target)
    }
    val folder = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocumentTree()) { tree ->
        tree?.let { list.uploadFolder(it.toString(), target) }
    }
    return UploadPickers(
        files = { target = it; files.launch(arrayOf("*/*")) },
        photos = { target = it; photos.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageAndVideo)) },
        folder = { target = it; folder.launch(null) },
    )
}

/** The ways to send from this phone. The folder has its own item: Android's file picker cannot pick one. */
@Composable
internal fun UploadItems(uploads: UploadPickers, close: () -> Unit) {
    PeeringMenuItem(stringResource(R.string.files_pick_files), { close(); uploads.files(null) }, icon = AppIcons.file)
    PeeringMenuItem(stringResource(R.string.files_plain_folder), { close(); uploads.folder(null) }, icon = Icons.Outlined.DriveFolderUpload)
    PeeringMenuItem(stringResource(R.string.files_pick_photos), { close(); uploads.photos(null) }, icon = Icons.Outlined.PhotoLibrary)
}
