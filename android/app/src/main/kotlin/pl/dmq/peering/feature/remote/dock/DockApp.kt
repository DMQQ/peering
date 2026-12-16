package pl.dmq.peering.feature.remote.dock

/** One of the Mac's apps as the dock draws it: its icon, with a dot under it while it runs. */
data class DockApp(val bundleIdentifier: String, val title: String, val iconData: String?, val isRunning: Boolean)

/** What a long press on an app offers. [Minimise] and [Close] act on every window the app has, as an app's menu in the Mac's Dock does. */
sealed interface DockAppAction {
    data object NewWindow : DockAppAction

    data object Open : DockAppAction

    data class Minimise(val windowIds: List<Long>) : DockAppAction

    data class Close(val windowIds: List<Long>) : DockAppAction

    data object KillApp : DockAppAction
}
