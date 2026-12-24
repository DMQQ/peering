package pl.dmq.peering.feature.stage

import org.junit.Assert.assertEquals
import org.junit.Test
import pl.dmq.peering.session.recovery.ReconnectChecklist.Reached

class ReconnectDetailTest {
    @Test
    fun aRetryIsOfferedOnlyWhenTheNextAttemptIsAtLeastTwoSecondsAway() {
        assertEquals(ReconnectDetail.Kind.STAGE, ReconnectDetail.kind(waitSeconds = 1.9, hasFailure = false))
        assertEquals(ReconnectDetail.Kind.COUNTDOWN, ReconnectDetail.kind(waitSeconds = 2.0, hasFailure = true))
    }

    @Test
    fun betweenAttemptsTheLastFailureReplacesTheStagesWording() {
        assertEquals(ReconnectDetail.Kind.FAILURE, ReconnectDetail.kind(waitSeconds = 0.0, hasFailure = true))
    }

    @Test
    fun theMarkFollowsTheRedialAndCompletesOnRecovery() {
        assertEquals(0, ReconnectDetail.markStage(Reached.NothingYet))
        assertEquals(1, ReconnectDetail.markStage(Reached.Handshake))
        assertEquals(2, ReconnectDetail.markStage(Reached.Ready))
        assertEquals(2, ReconnectDetail.markStage(Reached.Recovered))
    }
}
