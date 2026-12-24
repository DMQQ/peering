package pl.dmq.peering.session.screen.dock

/** One app in the phone's copy of the Dock. */
data class DockApplicationRow<App>(val app: App, val isRunning: Boolean)
