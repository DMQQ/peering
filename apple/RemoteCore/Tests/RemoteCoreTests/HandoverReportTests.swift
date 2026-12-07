import Foundation
import Testing

@testable import RemoteCore

@Suite("Reporting a move onto the relay")
struct HandoverReportTests {
    private let pending = HandoverReport.Pending(trigger: .networkChange, startedAt: 100, usedPreparedRoute: true)

    @Test("the report carries the trigger, the outcome and the time from the start of the move")
    func reportCarriesTiming() {
        let report = HandoverReport(pending, outcome: .followed, now: 101.25)
        #expect(report.trigger == .networkChange)
        #expect(report.outcome == .followed)
        #expect(report.usedPreparedRoute)
        #expect(report.milliseconds == 1250)
        #expect(report.errorDomain == nil)
    }

    @Test("a failed route keeps the error's domain and code, never its message")
    func failureKeepsDomainAndCode() {
        let error = NSError(domain: "RelaySignalling", code: 7, userInfo: [NSLocalizedDescriptionKey: "203.0.113.7 refused"])
        let report = HandoverReport(pending, outcome: .noRoute, now: 103, error: error)
        #expect(report.errorDomain == "RelaySignalling")
        #expect(report.errorCode == 7)
    }

    @Test("a pong or a picture after the move reached the relay shows the Mac followed")
    func followedByReplyOrPicture() {
        #expect(HandoverReport.macFollowed(movedAt: 100, lastReplyAt: 100.4, lastPictureAt: nil))
        #expect(HandoverReport.macFollowed(movedAt: 100, lastReplyAt: 95, lastPictureAt: 100.2))
    }

    @Test("anything from before the move, or a move that never reached the relay, shows nothing")
    func nothingBeforeTheMove() {
        #expect(!HandoverReport.macFollowed(movedAt: 100, lastReplyAt: 99, lastPictureAt: 99.5))
        #expect(!HandoverReport.macFollowed(movedAt: nil, lastReplyAt: 120, lastPictureAt: 120))
    }
}
