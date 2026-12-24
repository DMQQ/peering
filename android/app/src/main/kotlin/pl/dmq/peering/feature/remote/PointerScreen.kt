package pl.dmq.peering.feature.remote

import pl.dmq.peering.session.screen.pointer.PointerTravel
import pl.dmq.peering.session.screen.pointer.ScreenSize

/** The picture's size in the computer's points, which the pointer's travel is measured against. */
internal fun pointerScreen(state: RemoteUiState): ScreenSize =
    state.picturePixels?.let { PointerTravel.pointSize(ScreenSize(it.width, it.height)) } ?: ScreenSize(1440.0, 900.0)
