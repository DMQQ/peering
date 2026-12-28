import Foundation
import RemoteCore
import Testing

@testable import PeeringKit

@Suite struct AgentChangeOverviewWaitingTests {
    private func edit(_ path: String) -> AgentFileEdit {
        AgentFileEdit(path: path, diff: "+a")
    }

    @Test func noReportAndNothingFromTheTranscriptIsStillWaiting() {
        #expect(AgentChangeOverview(report: nil, edits: []).isAwaitingReport)
    }

    @Test func anEmptyReportIsAnAnswer() {
        let report = AgentChangesReport(isRepository: true, files: [], paths: [], truncated: false)

        #expect(!AgentChangeOverview(report: report, edits: []).isAwaitingReport)
    }

    @Test func editsTheTranscriptAlreadyShowsAreNotWaitedFor() {
        #expect(!AgentChangeOverview(report: nil, edits: [edit("a.swift")]).isAwaitingReport)
    }

    @Test func aSearchThatMatchesNothingIsNotWaiting() {
        #expect(!AgentChangeOverview(report: nil, edits: [edit("a.swift")], search: "zzz").isAwaitingReport)
    }
}
