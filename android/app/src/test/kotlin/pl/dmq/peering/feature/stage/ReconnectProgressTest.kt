package pl.dmq.peering.feature.stage

import org.junit.Assert.assertEquals
import org.junit.Test
import pl.dmq.peering.session.recovery.LinkRecoveryIndicator.Stage
import pl.dmq.peering.session.recovery.ReconnectChecklist.Reached

class ReconnectProgressTest {
    @Test
    fun `a redial whose session is ready again waits only for the picture`() {
        assertEquals(Reached.Ready, ReconnectProgress.reached(Stage.Redialling(2, overRelay = false), sessionReady = true))
    }

    @Test
    fun `a redial still dialling has got nowhere yet`() {
        assertEquals(Reached.NothingYet, ReconnectProgress.reached(Stage.Redialling(1, overRelay = null), sessionReady = false))
    }

    @Test
    fun `a stall has nothing to advance until the host answers`() {
        assertEquals(Reached.NothingYet, ReconnectProgress.reached(Stage.WaitingForHost, sessionReady = true))
        assertEquals(Reached.NothingYet, ReconnectProgress.reached(Stage.MovingToRelay, sessionReady = true))
    }

    @Test
    fun `no stage means nothing to show`() {
        assertEquals(Reached.NothingYet, ReconnectProgress.reached(null, sessionReady = true))
    }

    @Test
    fun aRedialWhoseHandshakeIsRunningIsAtTheSecuringStep() {
        assertEquals(Reached.Handshake, ReconnectProgress.reached(Stage.Redialling(1, overRelay = false), sessionReady = false, handshaking = true))
        assertEquals(Reached.NothingYet, ReconnectProgress.reached(Stage.WaitingForHost, sessionReady = false, handshaking = true))
    }
}
