package pl.dmq.peering.session.screen.layout

import pl.dmq.peering.wire.Modifiers

/** A keystroke offered beside the pointer controls. Its label and icon are the view's, looked up by [id]. */
data class SideKey(val id: String, val keyCode: Int, val modifiers: Modifiers)
