package pl.dmq.peering.feature.share

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.session.controller.SessionPhase
import pl.dmq.peering.session.history.SessionRecord

class ShareReconnectTest {
    private fun record(host: String, startedAt: Long) =
        SessionRecord(id = startedAt, hostId = host, hostName = host, startedAt = startedAt, path = SessionRecord.Path.LAN)

    @Test
    fun theLastComputerIsTheNewestStillPaired() {
        val records = listOf(record("gone", 300), record("old", 100), record("recent", 200))

        assertEquals("recent", LastComputer.of(null, records, paired = setOf("old", "recent")))
    }

    @Test
    fun theComputerOfTheSessionHeldWinsOverHistory() {
        val records = listOf(record("recent", 200))

        assertEquals("held", LastComputer.of("held", records, paired = setOf("held", "recent")))
    }

    @Test
    fun aHeldComputerThatIsNoLongerPairedFallsBackToHistory() {
        assertEquals("recent", LastComputer.of("unpaired", listOf(record("recent", 200)), paired = setOf("recent")))
    }

    @Test
    fun withNothingPairedThereIsNothingToDial() {
        assertNull(LastComputer.of(null, listOf(record("a", 1)), paired = emptySet()))
    }

    @Test
    fun aShareDialsTheLastComputerOnce() {
        val reconnect = ShareReconnect()
        val dialled = mutableListOf<String>()

        assertTrue(reconnect.begin("mac", sessionOpen = false) { dialled += it })

        assertEquals(listOf("mac"), dialled)
        assertEquals("mac", reconnect.hostId.value)
    }

    @Test
    fun aSessionAlreadyOpenIsLeftAlone() {
        val reconnect = ShareReconnect()

        assertFalse(reconnect.begin("mac", sessionOpen = true) { error("must not dial") })
        assertNull(reconnect.hostId.value)
    }

    @Test
    fun noKnownComputerMeansNoDial() {
        assertFalse(ShareReconnect().begin(null, sessionOpen = false) { error("must not dial") })
    }

    @Test
    fun cancellingStopsTheAttemptTheShareStarted() {
        val reconnect = ShareReconnect()
        reconnect.begin("mac", sessionOpen = false) {}
        var ended = 0

        reconnect.cancel { ended++ }

        assertEquals(1, ended)
        assertNull(reconnect.hostId.value)
    }

    @Test
    fun cancellingWithNoAttemptEndsNothing() {
        ShareReconnect().cancel { error("must not end a session the share did not start") }
    }

    @Test
    fun finishingForgetsTheComputerSoALaterFailureIsNotTheSharesBusiness() {
        val reconnect = ShareReconnect()
        reconnect.begin("mac", sessionOpen = false) {}
        reconnect.finish()

        assertFalse(SharePhase.dialFailed(reconnect.hostId.value, SessionPhase.Ended))
    }

    @Test
    fun theDialIsUnderWayUntilTheSessionIsReadyOrOver() {
        assertTrue(SharePhase.dialling("mac", null))
        assertTrue(SharePhase.dialling("mac", SessionPhase.Connecting(SessionRecord.Path.LAN)))
        assertTrue(SharePhase.dialling("mac", SessionPhase.Reconnecting(1)))
        assertFalse(SharePhase.dialling("mac", SessionPhase.Ended))
        assertFalse(SharePhase.dialling(null, SessionPhase.Connecting(SessionRecord.Path.LAN)))
    }

    @Test
    fun aSessionThatEndsWithoutBeingReadyIsAFailedDial() {
        assertTrue(SharePhase.dialFailed("mac", SessionPhase.Ended))
        assertFalse(SharePhase.dialFailed("mac", SessionPhase.Connecting(SessionRecord.Path.LAN)))
        assertFalse(SharePhase.dialFailed(null, SessionPhase.Ended))
    }

    @Test
    fun theStageNamesTheDialAndItsFailure() {
        assertEquals(SendStage.CONNECTING, SendStage.of(waiting = 1, computerReady = false, canBrowseFiles = false, dialling = true))
        assertEquals(SendStage.CONNECT_FAILED, SendStage.of(waiting = 1, computerReady = false, canBrowseFiles = false, dialFailed = true))
        assertEquals(SendStage.CHOOSING, SendStage.of(waiting = 1, computerReady = true, canBrowseFiles = true, dialling = true))
        assertEquals(SendAction.PREPARING, SendAction.of(started = false, uploading = false, hasFolder = true, preparing = true))
    }
}
