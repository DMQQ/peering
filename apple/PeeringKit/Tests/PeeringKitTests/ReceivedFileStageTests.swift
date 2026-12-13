import Testing

@testable import PeeringKit

@Suite("Where a file the Mac offered is")
struct ReceivedFileStageTests {
    @Test("before Save the offer is only offered, whatever the Files screen's download is doing")
    func notAcceptedIsOffered() {
        #expect(ReceivedFileStage(accepted: false, finished: true, failure: "x", progress: "50%") == .offered)
    }

    @Test("after Save with nothing back yet it is fetching")
    func fetching() {
        #expect(ReceivedFileStage(accepted: true, finished: false, failure: nil, progress: nil) == .fetching(progress: nil))
        #expect(ReceivedFileStage(accepted: true, finished: false, failure: nil, progress: "Downloading") == .fetching(progress: "Downloading"))
    }

    @Test("a failure is shown with its reason")
    func failed() {
        #expect(ReceivedFileStage(accepted: true, finished: false, failure: "The Mac stopped answering.", progress: nil) == .failed(reason: "The Mac stopped answering."))
    }

    @Test("a finished file wins over a failure left from an earlier try")
    func finishedWins() {
        #expect(ReceivedFileStage(accepted: true, finished: true, failure: "old", progress: nil) == .saved)
    }
}
