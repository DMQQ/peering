package pl.dmq.peering.session.agent.changes

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.wire.AgentChangesReport

class ChangeOverviewWaitingTest {
    private val edit = FileEdit("a.kt", "+a")

    @Test
    fun noReportAndNothingFromTheTranscriptIsStillWaiting() {
        assertTrue(ChangeOverview.of(null, emptyList()).isAwaitingReport)
    }

    @Test
    fun anEmptyReportIsAnAnswer() {
        assertFalse(ChangeOverview.of(AgentChangesReport(true, emptyList(), emptyList()), emptyList()).isAwaitingReport)
    }

    @Test
    fun editsTheTranscriptAlreadyShowsAreNotWaitedFor() {
        assertFalse(ChangeOverview.of(null, listOf(edit)).isAwaitingReport)
    }

    @Test
    fun aSearchThatMatchesNothingIsNotWaiting() {
        assertFalse(ChangeOverview.of(null, listOf(edit), search = "zzz").isAwaitingReport)
    }
}
