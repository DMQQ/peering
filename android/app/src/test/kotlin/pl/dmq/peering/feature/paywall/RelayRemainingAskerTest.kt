package pl.dmq.peering.feature.paywall

import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Test

class RelayRemainingAskerTest {
    private var now = 1_000.0
    private var metered = true
    private var live = false
    private var answer: Long? = 1_500
    private val asked = mutableListOf<String>()
    private val heard = mutableListOf<Long>()

    private val asker = RelayRemainingAsker(
        isMetered = { metered },
        pairedHosts = { listOf("old", "recent") },
        lastConnectedAtSeconds = { mapOf("old" to 10.0, "recent" to 500.0) },
        relayedSessionLive = { live },
        nowSeconds = { now },
        ask = { host -> asked += host; answer },
        onRemaining = { heard += it },
        onFailure = { failure -> throw failure },
    )

    @Test
    fun `it asks about the host connected to most recently and passes the figure on`() = runTest {
        asker.askIfDue()

        assertEquals(listOf("recent"), asked)
        assertEquals(listOf(1_500L), heard)
    }

    @Test
    fun `it does not ask again within a minute`() = runTest {
        asker.askIfDue()
        now += 30
        asker.askIfDue()
        now += 31
        asker.askIfDue()

        assertEquals(2, asked.size)
    }

    @Test
    fun `it does not ask on an unmetered plan or while a relayed session is live`() = runTest {
        metered = false
        asker.askIfDue()
        metered = true
        live = true
        asker.askIfDue()

        assertEquals(emptyList<String>(), asked)
    }

    @Test
    fun `a relay with no figure leaves the count alone`() = runTest {
        answer = null
        asker.askIfDue()

        assertEquals(emptyList<Long>(), heard)
    }
}
