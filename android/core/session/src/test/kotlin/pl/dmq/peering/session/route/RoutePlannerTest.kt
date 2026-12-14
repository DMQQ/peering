package pl.dmq.peering.session.route

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class RoutePlannerTest {
    private fun facts(
        local: Boolean = false,
        discovered: Boolean = false,
        remembered: Boolean = false,
        hotspot: Boolean = false,
        tailnet: Boolean = false,
        relay: Boolean = false,
    ) = RouteFacts(local, discovered, remembered, hotspot, tailnet, relay)

    private val everyCombination: List<RouteFacts> = (0 until 64).map { bits ->
        facts(
            local = bits and 1 != 0,
            discovered = bits and 2 != 0,
            remembered = bits and 4 != 0,
            hotspot = bits and 8 != 0,
            tailnet = bits and 16 != 0,
            relay = bits and 32 != 0,
        )
    }

    @Test
    fun aListingCountsOnALocalNetworkOnTheHotspotAndOnCellular() {
        assertTrue(RoutePlanner.canUseDiscovered(facts(local = true, discovered = true)))
        assertTrue(RoutePlanner.canUseDiscovered(facts(discovered = true, hotspot = true)))
        assertTrue(RoutePlanner.canUseDiscovered(facts(discovered = true)))
        assertFalse(RoutePlanner.canUseDiscovered(facts(local = true)))
    }

    @Test
    fun theHotspotAddressCountsWhileThePhoneReportsCellularAndNotOnALocalNetwork() {
        assertTrue(RoutePlanner.canUseHotspot(facts(hotspot = true)))
        assertFalse(RoutePlanner.canUseHotspot(facts(local = true, hotspot = true)))
    }

    @Test
    fun aRememberedLocalAddressCountsOnALocalNetworkAndNeverFromCellular() {
        assertTrue(RoutePlanner.canUseRememberedAddress(facts(local = true, remembered = true)))
        assertFalse(RoutePlanner.canUseRememberedAddress(facts(remembered = true)))
    }

    @Test
    fun theLocalSourcePrefersTheListingThenTheHotspotThenARememberedAddress() {
        assertEquals(LanAddressSource.Discovered, RoutePlanner.lanSource(facts(discovered = true, hotspot = true)))
        assertEquals(LanAddressSource.Hotspot, RoutePlanner.lanSource(facts(remembered = true, hotspot = true)))
        assertEquals(LanAddressSource.Remembered, RoutePlanner.lanSource(facts(local = true, remembered = true)))
        assertNull(RoutePlanner.lanSource(facts(tailnet = true, relay = true)))
    }

    @Test
    fun relaunchedOnTheHotspotTheHotspotAddressIsDialledNotTailscale() {
        val seen = facts(remembered = true, hotspot = true, tailnet = true, relay = true)

        assertEquals(RoutePlan.Lan(LanAddressSource.Hotspot, racingRelay = true), RoutePlanner.plan(RouteIntent.Automatic, seen))
    }

    @Test
    fun theMenuOffersLocalOnTheHotspotWhenTheHostHasStoppedAdvertising() {
        assertTrue(RoutePlanner.isAvailable(RouteIntent.Lan, facts(hotspot = true, relay = true)))
    }

    @Test
    fun anExplicitRelayChoiceIsARelayDialNeverTailscale() {
        assertEquals(RoutePlan.Relay, RoutePlanner.plan(RouteIntent.Relay, facts(tailnet = true, relay = true)))
    }

    @Test
    fun awayFromHomeOnCellularWithTailscaleDialsTailscaleRacingTheRelay() {
        assertEquals(
            RoutePlan.Tailnet(racingRelay = true),
            RoutePlanner.plan(RouteIntent.Automatic, facts(remembered = true, tailnet = true, relay = true)),
        )
    }

    @Test
    fun aTailnetWithNoRelayLeftStillConnects() {
        assertEquals(RoutePlan.Tailnet(racingRelay = false), RoutePlanner.plan(RouteIntent.Automatic, facts(tailnet = true)))
    }

    @Test
    fun atHomeOnWifiWithTheHostListedDialsLocalRacingTheRelay() {
        assertEquals(
            RoutePlan.Lan(LanAddressSource.Discovered, racingRelay = true),
            RoutePlanner.plan(RouteIntent.Automatic, facts(local = true, discovered = true, tailnet = true, relay = true)),
        )
    }

    @Test
    fun automaticNeverReturnsUnavailableAndWaitsOnlyWhenNoRouteExists() {
        for (seen in everyCombination) {
            val plan = RoutePlanner.plan(RouteIntent.Automatic, seen)
            val anyRoute = RoutePlanner.lanSource(seen) != null || seen.hasTailnetAddress || seen.relayAllowed
            assertTrue(plan != RoutePlan.Unavailable)
            assertEquals("$seen", !anyRoute, plan == RoutePlan.Wait)
        }
    }

    @Test
    fun anExplicitChoiceNeverWaitsAndNeverRaces() {
        for (seen in everyCombination) {
            for (intent in listOf(RouteIntent.Lan, RouteIntent.Relay, RouteIntent.Tailnet)) {
                val plan = RoutePlanner.plan(intent, seen)
                assertTrue(plan != RoutePlan.Wait)
                if (plan is RoutePlan.Lan) assertFalse(plan.racingRelay)
                if (plan is RoutePlan.Tailnet) assertFalse(plan.racingRelay)
            }
        }
    }

    @Test
    fun automaticTakesLocalWheneverTheLocalMenuItemIsOffered() {
        for (seen in everyCombination) {
            if (RoutePlanner.isAvailable(RouteIntent.Lan, seen)) {
                assertTrue("$seen", RoutePlanner.plan(RouteIntent.Automatic, seen) is RoutePlan.Lan)
            }
        }
    }

    @Test
    fun aRaceWithTheRelayHappensExactlyWhenTheRelayIsAllowed() {
        for (seen in everyCombination) {
            when (val plan = RoutePlanner.plan(RouteIntent.Automatic, seen)) {
                is RoutePlan.Lan -> assertEquals(seen.relayAllowed, plan.racingRelay)
                is RoutePlan.Tailnet -> assertEquals(seen.relayAllowed, plan.racingRelay)
                else -> Unit
            }
        }
    }

    @Test
    fun dialllingNowIsAllowedExactlyWhenAutomaticHasARoute() {
        for (seen in everyCombination) {
            assertEquals(RoutePlanner.plan(RouteIntent.Automatic, seen) != RoutePlan.Wait, RoutePlanner.canDialNow(seen))
        }
    }

    @Test
    fun aRemoteRouteWaitsWhileTheLaunchIsYoungerThanTheSweep() {
        assertTrue(RoutePlanner.waitsForFirstDiscoverySweep(RoutePlan.Relay, 100.0, 900.0))
        assertTrue(RoutePlanner.waitsForFirstDiscoverySweep(RoutePlan.Tailnet(racingRelay = true), 100.0, 900.0))
        assertFalse(RoutePlanner.waitsForFirstDiscoverySweep(RoutePlan.Lan(LanAddressSource.Hotspot, racingRelay = true), 100.0, 900.0))
        assertFalse(RoutePlanner.waitsForFirstDiscoverySweep(RoutePlan.Relay, 900.0, 900.0))
        assertFalse(RoutePlanner.waitsForFirstDiscoverySweep(RoutePlan.Wait, 100.0, 900.0))
        assertFalse(RoutePlanner.waitsForFirstDiscoverySweep(RoutePlan.Unavailable, 100.0, 900.0))
    }

    @Test
    fun aLocalSessionKeepsItsNetworkOnWifiOrOnItsOwnHotspotButNotOnPlainCellular() {
        assertTrue(RoutePlanner.lanSessionHasItsNetwork(facts(local = true)))
        assertTrue(RoutePlanner.lanSessionHasItsNetwork(facts(hotspot = true)))
        assertFalse(RoutePlanner.lanSessionHasItsNetwork(facts(remembered = true, tailnet = true, relay = true)))
    }
}
