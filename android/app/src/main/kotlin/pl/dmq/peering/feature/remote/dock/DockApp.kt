package pl.dmq.peering.feature.remote.dock

/** One of the Mac's apps as the dock draws it: its icon, with a dot under it while it runs. */
data class DockApp(val bundleIdentifier: String, val title: String, val iconData: String?, val isRunning: Boolean)
