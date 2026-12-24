package pl.dmq.peering.feature.settings

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class DiagnosticsTextTest {
    private val facts = DiagnosticsFacts(
        appVersion = "1.4",
        build = "12",
        deviceModel = "Pixel 9",
        androidRelease = "15",
        protocolVersion = 7,
        paidRelay = true,
        allowsRelay = false,
        deviceId = "abc123",
        state = "Idle",
        picturePath = null,
        lastFailure = null,
        pairedCount = 2,
        terminals = 0,
        recentSessions = emptyList(),
    )

    @Test
    fun theReportSaysWhatIsInstalledAndThatNothingHasRunYet() {
        assertEquals(
            "Peering 1.4 (12)\nPixel 9, Android 15\nApp version: 7 (the mobile and Mac apps must match)\n\n" +
                "Plan: paid\nRelay allowed: no\nDevice ID: abc123\n\n" +
                "State: Idle\nPicture path: none\nLast failure: none\nPaired Macs: 2\nMac terminals open: 0\n\nNo sessions recorded yet.",
            diagnosticsText(facts),
        )
    }

    @Test
    fun onlyTheThreeNewestSessionsAreCarried() {
        val text = diagnosticsText(facts.copy(recentSessions = listOf("one", "two", "three", "four")))

        assertTrue(text.endsWith("Last 3 session(s):\n  one\n  two\n  three"))
    }
}
