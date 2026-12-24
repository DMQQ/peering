package pl.dmq.peering.feature.remote.dock

import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import pl.dmq.peering.feature.remote.CommandSink
import pl.dmq.peering.session.screen.dock.ApplicationUsage
import pl.dmq.peering.wire.LaunchApplication

/**
 * Asks the Mac to open or raise an app, once: a tap while that app is still pending does nothing. The dock and the Apps
 * panel share one, so an app asked for in one is not asked for again from the other.
 */
class ApplicationLauncher(
    private val sink: CommandSink,
    private val usage: ApplicationUsage?,
    private val seconds: () -> Double,
) {
    private val pending = MutableStateFlow(PendingLaunches())

    /** Changes whenever a launch begins or times out, which is when a spinner must look again. */
    val launches: StateFlow<PendingLaunches> = pending.asStateFlow()

    /** [shownApplication] is the app whose picture has arrived, not merely the one chosen: the Mac may not have built that stream yet. */
    fun isLaunching(bundleIdentifier: String, shownApplication: String?): Boolean =
        pending.value.isPending(bundleIdentifier, shownApplication, seconds())

    /** True when the request was sent, false when the app is already being opened. */
    fun open(bundleIdentifier: String, shownApplication: String?): Boolean {
        if (isLaunching(bundleIdentifier, shownApplication)) return false
        usage?.record(bundleIdentifier)
        pending.update { it.begin(bundleIdentifier, seconds()) }
        sink.send(LaunchApplication(bundleIdentifier))
        return true
    }

    fun prune() {
        pending.update { it.pruned(seconds()) }
    }
}
