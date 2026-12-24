package pl.dmq.peering.wire

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class AgentGitHubWireTest {
    private val id = "6F9619FF-8B86-D011-B42D-00C04FC964FF"

    @Test
    fun requestsAndActionsTravelAsTheMacReadsThem() {
        fun action(action: AgentGitHubAction) = AgentRequest.GitHubAction(id, action)
        fun wrapped(json: String) = """{"githubAction":{"sessionID":"$id","action":$json}}"""
        val requests = listOf(
            AgentRequest.GitHub(id) to """{"github":{"sessionID":"$id"}}""",
            action(AgentGitHubAction.CreatePullRequest(draft = false)) to wrapped("""{"createPullRequest":{"draft":false}}"""),
            action(AgentGitHubAction.Merge(7, "sha", AgentGitHubMergeMethod.SQUASH)) to
                wrapped("""{"merge":{"number":7,"headCommit":"sha","method":"squash"}}"""),
            action(AgentGitHubAction.RerunFailedJobs(9_000_000_000)) to wrapped("""{"rerunFailedJobs":{"runID":9000000000}}"""),
        )
        for ((request, json) in requests) {
            assertTrue("$request wrote ${request.toJson()}", jsonEquals(request.toJson(), json))
            assertEquals(request, AgentRequest.parse(json))
        }
    }

    @Test
    fun aReportWithStatesThisBuildNeverHeardOfStillReads() {
        val json = """{"github":{"sessionID":"$id","report":{"branch":"main","pullRequest":{"number":7,"title":"t","url":"u",""" +
            """"state":"SOMETHING_NEW","isDraft":false,"mergeable":"UNKNOWN","headCommit":"sha",""" +
            """"checks":{"passed":1,"failed":0,"pending":2}},"runs":[{"id":9000000000,"name":"CI","title":"t",""" +
            """"status":"in_progress","url":"u"}]}}}"""

        val report = (AgentEvent.parse(json) as AgentEvent.GitHub).report

        assertEquals("SOMETHING_NEW", report.pullRequest?.state)
        assertEquals(9_000_000_000, report.runs.single().id)
    }

    @Test
    fun aFailedReadAndAResultRead() {
        val failed = AgentEvent.parse("""{"github":{"sessionID":"$id","report":{"problem":"gh is not signed in","runs":[]}}}""")
        val result = AgentEvent.parse(
            """{"githubResult":{"sessionID":"$id","result":{"action":{"rerunFailedJobs":{"runID":3}},"succeeded":true,"message":"m"}}}""",
        )

        assertEquals(AgentEvent.GitHub(id, AgentGitHubReport(problem = "gh is not signed in", runs = emptyList())), failed)
        assertEquals(AgentEvent.GitHubResult(id, AgentGitHubResult(AgentGitHubAction.RerunFailedJobs(3), true, "m")), result)
    }
}
