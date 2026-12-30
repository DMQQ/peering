import Foundation
import Testing

@testable import RemoteCore

@Suite("Preview requests that nobody reads")
struct PreviewRequestTableTests {
    @Test func aStreamNobodyReadsIsEndedInsteadOfGrowingForever() async {
        let table = PreviewRequestTable()
        let (stream, continuation) = AsyncStream<PreviewProxyEvent>.makeStream(
            bufferingPolicy: .bufferingOldest(2)
        )
        let id = table.register(continuation)
        for _ in 0..<5 { table.deliver(.body(id: id, data: Data([1]))) }

        var received = 0
        for await _ in stream { received += 1 }
        #expect(received == 2)
        // Still open to the table, which is what makes the stream's termination handler tell the Mac to stop.
        let wasOpen = table.remove(id)
        #expect(wasOpen, "the Mac would go on sending a page nobody reads")
    }

    @Test func aLostLinkEndsEveryOpenPreviewWithTheReason() async {
        let table = PreviewRequestTable()
        let (first, firstContinuation) = AsyncStream<PreviewProxyEvent>.makeStream()
        let (second, secondContinuation) = AsyncStream<PreviewProxyEvent>.makeStream()
        let firstID = table.register(firstContinuation)
        let secondID = table.register(secondContinuation)
        table.deliver(.head(id: firstID, status: 200, headers: []))

        table.failAll(.disconnected)
        // Too late to be read: the request is over.
        table.deliver(.body(id: firstID, data: Data([1])))
        // Without this a table that never finishes a stream would hang the test instead of failing it.
        firstContinuation.finish()
        secondContinuation.finish()

        #expect(await events(of: first) == [.head(id: firstID, status: 200, headers: []), .failure(id: firstID, reason: .disconnected)])
        #expect(await events(of: second) == [.failure(id: secondID, reason: .disconnected)])
        let stillOpen = [table.remove(firstID), table.remove(secondID)]
        #expect(stillOpen == [false, false], "an ended request was left in the table")
    }

    private func events(of stream: AsyncStream<PreviewProxyEvent>) async -> [PreviewProxyEvent] {
        var events: [PreviewProxyEvent] = []
        for await event in stream { events.append(event) }
        return events
    }
}
