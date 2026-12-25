package pl.dmq.peering.feature.remote

import androidx.compose.runtime.Composable
import androidx.compose.ui.res.stringResource
import pl.dmq.peering.R
import pl.dmq.peering.session.path.PathKind
import pl.dmq.peering.session.history.SessionRecord

internal fun SessionRecord.Path.labelRes(): Int = when (this) {
    SessionRecord.Path.LAN -> R.string.overlay_path_lan
    SessionRecord.Path.RELAY -> R.string.overlay_path_relay
    SessionRecord.Path.DIRECT -> R.string.overlay_path_direct
}

/** Where the session was dialled, and where the picture went when that differs, as the iPhone's chip says it. */
@Composable
internal fun pathTitle(path: SessionRecord.Path, moved: PathKind?): String {
    val dialled = stringResource(path.labelRes())
    if (path != SessionRecord.Path.RELAY || moved == null || moved == PathKind.RELAY) return dialled
    return if (moved == PathKind.LAN) stringResource(R.string.overlay_path_lan) else "$dialled\u00B7${moved.badge}"
}
