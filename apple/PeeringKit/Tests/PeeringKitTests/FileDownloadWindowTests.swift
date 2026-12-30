import RemoteCore
import Testing

@testable import PeeringKit

@Suite struct FileDownloadWindowTests {
    private let chunk = Int64(FileDownloadLimits.chunkBytes)

    @Test func theFirstPieceIsAskedForBlind() {
        var window = FileDownloadWindow()
        #expect(window.first() == 0)
        #expect(window.inFlight == 1)
        #expect(window.fraction == nil)
    }

    @Test func aBigFileKeepsTheWindowFull() {
        var window = FileDownloadWindow()
        _ = window.first()
        let next = window.received(count: Int(chunk), totalBytes: chunk * 100)
        #expect(next.count == FileDownloadLimits.window)
        #expect(next.first == chunk)
        #expect(window.inFlight == FileDownloadLimits.window)
    }

    @Test func eachArrivalAsksForExactlyOneMoreOnceTheWindowIsFull() {
        var window = FileDownloadWindow()
        _ = window.first()
        _ = window.received(count: Int(chunk), totalBytes: chunk * 100)
        let next = window.received(count: Int(chunk), totalBytes: chunk * 100)
        #expect(next.count == 1)
        #expect(next.first == chunk * Int64(FileDownloadLimits.window + 1))
    }

    @Test func aSmallFileAsksForNothingMore() {
        var window = FileDownloadWindow()
        _ = window.first()
        let next = window.received(count: 100, totalBytes: 100)
        #expect(next.isEmpty)
        #expect(window.isComplete)
        #expect(window.fraction == 1)
    }

    @Test func itNeverAsksPastTheEnd() {
        var window = FileDownloadWindow()
        _ = window.first()
        let next = window.received(count: Int(chunk), totalBytes: chunk * 3 - 10)
        #expect(next == [chunk, chunk * 2])
    }

    @Test func itIsCompleteOnlyWhenEveryByteArrived() {
        var window = FileDownloadWindow()
        _ = window.first()
        _ = window.received(count: Int(chunk), totalBytes: chunk * 2)
        #expect(!window.isComplete)
        _ = window.received(count: Int(chunk), totalBytes: chunk * 2)
        #expect(window.isComplete)
    }

    /// The session reads "nothing in flight and not complete" as a Mac that sent less than it said, and fails the download at once.
    @Test func aShortPieceInTheMiddleLeavesNothingToWaitForAndTheFileIncomplete() {
        var window = FileDownloadWindow()
        _ = window.first()
        let total = chunk * 3
        #expect(window.accept(offset: 0, count: Int(chunk), totalBytes: total, freeDiskBytes: nil) == .success([chunk, chunk * 2]))
        #expect(window.accept(offset: chunk, count: 100, totalBytes: total, freeDiskBytes: nil) == .success([]))
        #expect(window.inFlight == 1)
        #expect(window.accept(offset: chunk * 2, count: Int(chunk), totalBytes: total, freeDiskBytes: nil) == .success([]))
        #expect(window.inFlight == 0)
        #expect(!window.isComplete)
        #expect(window.receivedBytes == chunk * 2 + 100)
    }

    @Test func theRestOfAShortPieceIsNotAcceptedAfterwards() {
        var window = FileDownloadWindow()
        _ = window.first()
        _ = window.accept(offset: 0, count: 100, totalBytes: chunk * 2, freeDiskBytes: nil)
        #expect(window.accept(offset: 100, count: 100, totalBytes: chunk * 2, freeDiskBytes: nil) == .failure(.unexpectedData))
        #expect(window.accept(offset: 0, count: 100, totalBytes: chunk * 2, freeDiskBytes: nil) == .failure(.unexpectedData))
    }
}
