package pl.dmq.peering.feature.connect

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class ConnectBusyTest {
    private fun state(connected: String?) =
        ConnectUiState(listing = HostListing.of(emptyList(), listOf(PairedHost("A", "Alpha")), setOf("A"), connected))

    @Test
    fun `pairing waits while a computer is connected`() {
        assertTrue(state(connected = "A").isBusy)
    }

    @Test
    fun `pairing is open with no connection`() {
        assertFalse(state(connected = null).isBusy)
        assertFalse(ConnectUiState().isBusy)
    }
}

class ConnectBusyWhileConnectingTest {
    @Test
    fun `a session that is still connecting keeps pairing closed`() {
        assertTrue(ConnectUiState(sessionOpen = true).isBusy)
        assertFalse(ConnectUiState(sessionOpen = false).isBusy)
    }
}
