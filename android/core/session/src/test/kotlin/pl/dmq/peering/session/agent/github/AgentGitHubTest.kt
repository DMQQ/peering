package pl.dmq.peering.session.agent.github

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import pl.dmq.peering.session.agent.AgentChatFixture
import pl.dmq.peering.wire.AgentEvent
import pl.dmq.peering.wire.AgentGitHubAction
import pl.dmq.peering.wire.AgentGitHubChecks
import pl.dmq.peering.wire.AgentGitHubPullRequest
import pl.dmq.peering.wire.AgentGitHubResult
import pl.dmq.peering.wire.AgentGitHubRun
import pl.dmq.peering.wire.AgentRequest

class AgentGitHubTest {
    private val create = AgentGitHubAction.CreatePullRequest(draft = false)

    private fun pullRequest(state: String = "OPEN", draft: Boolean = false, mergeable: String = "MERGEABLE", checks: AgentGitHubChecks = AgentGitHubChecks(1, 0, 0)) =
        AgentGitHubPullRequest(1, "t", "https://x", state, draft, mergeable, headCommit = "abc", checks = checks)

    private fun run(status: String, conclusion: String?) = AgentGitHubRun(1, "ci", "t", status, conclusion, "https://x")

    @Test
    fun onlyOneActionRunsPerChatAndItsResultFreesIt() {
        val fixture = AgentChatFixture()
        fixture.chat.performGitHub("A", create)
        fixture.chat.performGitHub("A", create)
        assertEquals(listOf<AgentRequest>(AgentRequest.GitHubAction("A", create)), fixture.sent)

        fixture.chat.onEvent(AgentEvent.GitHubResult("A", AgentGitHubResult(create, true, "ok")))
        assertNull(fixture.chat.github.value["A"]!!.busy)
        assertEquals("ok", fixture.chat.github.value["A"]!!.result!!.message)
    }

    @Test
    fun aRefusalWhileAnActionWaitsBecomesItsFailedResult() {
        val fixture = AgentChatFixture()
        fixture.chat.performGitHub("A", create)
        fixture.chat.onEvent(AgentEvent.Failed("A", "no"))
        assertEquals(AgentGitHubResult(create, false, "no"), fixture.chat.github.value["A"]!!.result)
    }

    @Test
    fun mergeIsOfferedOnlyForAnOpenCleanPullRequest() {
        assertTrue(AgentGitHubOffer.canMerge(pullRequest()))
        assertFalse(AgentGitHubOffer.canMerge(pullRequest(draft = true)))
        assertFalse(AgentGitHubOffer.canMerge(pullRequest(mergeable = "CONFLICTING")))
        assertFalse(AgentGitHubOffer.canMerge(pullRequest(state = "MERGED")))
    }

    @Test
    fun factsAreListedMostImportantFirst() {
        val facts = AgentGitHubOffer.facts(pullRequest(mergeable = "CONFLICTING", checks = AgentGitHubChecks(2, 1, 3)))
        assertEquals(
            listOf(AgentGitHubOffer.Fact.Conflicting, AgentGitHubOffer.Fact.ChecksFailing(1), AgentGitHubOffer.Fact.ChecksRunning(3)),
            facts,
        )
    }

    @Test
    fun aRunIsRerunOnlyWhenItFinishedWithoutGettingThrough() {
        assertTrue(AgentGitHubOffer.canRerun(run("completed", "failure")))
        assertFalse(AgentGitHubOffer.canRerun(run("completed", "success")))
        assertFalse(AgentGitHubOffer.canRerun(run("in_progress", null)))
        assertEquals(AgentGitHubOffer.RunTone.OTHER, AgentGitHubOffer.tone(run("completed", "cancelled")))
        assertEquals(AgentGitHubOffer.RunTone.FAILED, AgentGitHubOffer.tone(run("completed", "timed_out")))
        assertEquals(AgentGitHubOffer.RunTone.RUNNING, AgentGitHubOffer.tone(run("queued", null)))
    }
}
