package pl.dmq.peering.session.controller

import pl.dmq.peering.session.route.LanAddressSource
import pl.dmq.peering.session.route.RouteFacts
import pl.dmq.peering.session.route.RouteIntent
import pl.dmq.peering.session.route.RoutePlan
import pl.dmq.peering.session.route.RoutePlanner
import kotlin.time.Duration
import kotlin.time.Duration.Companion.milliseconds
import kotlin.time.Duration.Companion.seconds

/** Chooses the order of routes to a host from [RoutePlanner]'s decision: the local network first, Tailscale next, the relay behind them. */
object DialPlanner {
    /** How long a host just seen on the network is given to answer before the relay is tried. */
    val SEEN_TIMEOUT: Duration = 3.seconds

    /** A remembered address may be stale, so it is given less time. */
    val REMEMBERED_TIMEOUT: Duration = 3.seconds

    /** A Tailscale address is current whenever the phone is on a tailnet, so it gets the time a seen host does. */
    val TAILNET_TIMEOUT: Duration = SEEN_TIMEOUT

    /**
     * A remembered address is dialled with the relay racing behind it after this head start. A phone that has just
     * woken its radio can take a second to open a socket on the same network, and a relay that wins that race keeps
     * the whole session off the local network.
     */
    val RELAY_HEAD_START: Duration = 1500.milliseconds

    /** The relay races a Tailscale dial after this head start: long enough for a tailnet round trip, short enough that a dead tunnel costs little. */
    val TAILNET_RELAY_HEAD_START: Duration = 300.milliseconds

    /** The steps to try, in order. Empty when no route is allowed, which the caller reports as the host not being found. */
    fun plan(inputs: DialInputs): List<DialStep> {
        val relay = DialStep.Relay(startsAfter = Duration.ZERO).takeIf { inputs.relayAllowed }
        val intent = if (inputs.pairElsewhere) RouteIntent.Relay else RouteIntent.Automatic
        return when (val route = RoutePlanner.plan(intent, facts(inputs))) {
            RoutePlan.Relay -> listOfNotNull(relay)
            is RoutePlan.Lan -> lanSteps(route.source, inputs, relay)
            is RoutePlan.Tailnet -> {
                val address = checkNotNull(inputs.tailnet) { "a tailnet plan needs the tailnet address" }
                listOfNotNull(DialStep.Tailnet(address, TAILNET_TIMEOUT), relay?.copy(startsAfter = TAILNET_RELAY_HEAD_START))
            }
            RoutePlan.Wait, RoutePlan.Unavailable -> emptyList()
        }
    }

    private fun lanSteps(source: LanAddressSource, inputs: DialInputs, relay: DialStep.Relay?): List<DialStep> = when (source) {
        LanAddressSource.Discovered ->
            listOfNotNull(DialStep.Lan(checkNotNull(inputs.discovered), SEEN_TIMEOUT), relay?.copy(startsAfter = null))
        LanAddressSource.Hotspot ->
            listOfNotNull(DialStep.Lan(checkNotNull(inputs.hotspot), REMEMBERED_TIMEOUT), relay?.copy(startsAfter = RELAY_HEAD_START))
        LanAddressSource.Remembered ->
            listOfNotNull(DialStep.Lan(checkNotNull(inputs.remembered), REMEMBERED_TIMEOUT), relay?.copy(startsAfter = RELAY_HEAD_START))
    }

    private fun facts(inputs: DialInputs) = RouteFacts(
        phoneOnLocalNetwork = inputs.phoneOnLocalNetwork,
        hostDiscovered = inputs.discovered != null,
        hasRememberedLanAddress = inputs.remembered != null,
        hasHotspotAddress = inputs.hotspot != null,
        hasTailnetAddress = inputs.tailnet != null,
        relayAllowed = inputs.relayAllowed,
    )
}
