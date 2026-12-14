package pl.dmq.peering.session.route

/** Which way the user asked to reach the host: automatic picks the best route, the others are the connection menu's choices. */
enum class RouteIntent { Automatic, Lan, Relay, Tailnet }

/** Where a local dial gets the host's address from. */
enum class LanAddressSource { Discovered, Remembered, Hotspot }

/** The one route a dial takes. */
sealed interface RoutePlan {
    data class Lan(val source: LanAddressSource, val racingRelay: Boolean) : RoutePlan

    data class Tailnet(val racingRelay: Boolean) : RoutePlan

    data object Relay : RoutePlan

    /** Automatic only: the host is paired but nothing can reach it yet. Waited for, not refused. */
    data object Wait : RoutePlan

    /** An explicit choice this host cannot be reached by right now. The menu disables it. */
    data object Unavailable : RoutePlan
}

/**
 * What the phone knows about one host at the moment it picks a route, as yes or no. [phoneOnLocalNetwork] is Wi-Fi or
 * wired: a phone sharing its own connection as a hotspot reports cellular.
 */
data class RouteFacts(
    val phoneOnLocalNetwork: Boolean = false,
    /** Discovery lists the host right now. */
    val hostDiscovered: Boolean = false,
    /** A local address that reached this host before. */
    val hasRememberedLanAddress: Boolean = false,
    /** The host announced an address on this phone's own hotspot. */
    val hasHotspotAddress: Boolean = false,
    /** The host announced a Tailscale address and this phone is on a tailnet. */
    val hasTailnetAddress: Boolean = false,
    /** The relay is switched on and this host is pinned to it. */
    val relayAllowed: Boolean = false,
)

/** The app's only route decision, so the menu, a tap, a relaunch and a reconnect agree. Each rule is one named function. */
object RoutePlanner {
    fun plan(intent: RouteIntent, facts: RouteFacts): RoutePlan = when (intent) {
        RouteIntent.Automatic -> automaticPlan(facts)
        RouteIntent.Lan -> lanSource(facts)?.let { RoutePlan.Lan(it, racingRelay = false) } ?: RoutePlan.Unavailable
        RouteIntent.Relay -> if (facts.relayAllowed) RoutePlan.Relay else RoutePlan.Unavailable
        RouteIntent.Tailnet -> if (facts.hasTailnetAddress) RoutePlan.Tailnet(racingRelay = false) else RoutePlan.Unavailable
    }

    /** Whether the connection menu offers [intent] for this host: exactly when a dial with it would have a route. */
    fun isAvailable(intent: RouteIntent, facts: RouteFacts): Boolean = plan(intent, facts) != RoutePlan.Unavailable

    /** Whether a phone coming to the front should dial at once rather than wait out a reconnect delay. */
    fun canDialNow(facts: RouteFacts): Boolean = automaticPlan(facts) != RoutePlan.Wait

    /** Whether a session on the local network still has a network under it: Wi-Fi or cable, or the phone's own hotspot, which reports cellular. */
    fun lanSessionHasItsNetwork(facts: RouteFacts): Boolean = facts.phoneOnLocalNetwork || facts.hasHotspotAddress

    /**
     * A launch younger than discovery's first sweep holds back a remote route: dialled before the sweep, the relay won and the
     * phone stayed on it past a host on its own network.
     */
    fun waitsForFirstDiscoverySweep(plan: RoutePlan, millisecondsSinceLaunch: Double, sweepMilliseconds: Double): Boolean {
        if (millisecondsSinceLaunch >= sweepMilliseconds) return false
        return plan is RoutePlan.Tailnet || plan == RoutePlan.Relay
    }

    /** The local network first (free and fastest), then Tailscale (free), then the relay (metered), else wait. */
    fun automaticPlan(facts: RouteFacts): RoutePlan {
        lanSource(facts)?.let { return RoutePlan.Lan(it, racingRelay = facts.relayAllowed) }
        if (facts.hasTailnetAddress) return RoutePlan.Tailnet(racingRelay = facts.relayAllowed)
        return if (facts.relayAllowed) RoutePlan.Relay else RoutePlan.Wait
    }

    /** The local address to dial, or null when the local network cannot reach the host. */
    fun lanSource(facts: RouteFacts): LanAddressSource? = when {
        canUseDiscovered(facts) -> LanAddressSource.Discovered
        canUseHotspot(facts) -> LanAddressSource.Hotspot
        canUseRememberedAddress(facts) -> LanAddressSource.Remembered
        else -> null
    }

    /**
     * A current listing is a reachable host whatever the phone reports: on its own hotspot it reports cellular, and the listing
     * works. An automatic dial races the relay, so a listing left over from a network just left costs nothing.
     */
    fun canUseDiscovered(facts: RouteFacts): Boolean = facts.hostDiscovered

    /** The phone is the hotspot (it reports cellular) and the host has an address on it. */
    fun canUseHotspot(facts: RouteFacts): Boolean = facts.hasHotspotAddress && !facts.phoneOnLocalNetwork

    /** A remembered address is only worth dialling from a local network: from cellular it can only time out. */
    fun canUseRememberedAddress(facts: RouteFacts): Boolean = facts.hasRememberedLanAddress && facts.phoneOnLocalNetwork
}
