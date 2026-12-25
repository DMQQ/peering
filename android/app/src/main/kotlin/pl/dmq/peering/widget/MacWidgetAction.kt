package pl.dmq.peering.widget

import pl.dmq.peering.R

/** What the button beside a Mac does. A widget cannot hold a session, so every action opens the app. */
internal enum class MacWidgetAction(val title: Int, val symbol: Int) {
    OPEN(R.string.widget_action_open, R.drawable.ic_widget_arrow),
    UNLOCK(R.string.widget_action_unlock, R.drawable.ic_widget_unlock),
    WAKE(R.string.widget_action_wake, R.drawable.ic_widget_power),
    CONNECT(R.string.widget_action_connect, R.drawable.ic_widget_arrow),
    ;

    fun link(hostId: String): String = when (this) {
        OPEN, CONNECT -> WidgetLink.connect(hostId)
        UNLOCK -> WidgetLink.unlock(hostId)
        WAKE -> WidgetLink.wake(hostId)
    }

    companion object {
        fun of(status: MacWidgetStatus): MacWidgetAction = when (status) {
            MacWidgetStatus.InUse, MacWidgetStatus.Connected -> OPEN
            is MacWidgetStatus.Locked -> UNLOCK
            is MacWidgetStatus.Offline -> WAKE
            is MacWidgetStatus.LastConnected, MacWidgetStatus.NeverConnected -> CONNECT
        }
    }
}
