import Foundation
import Testing

@testable import RemoteCore

/// What a send's completion was told, and how many frames were let through to the wire.
private final class SendOutcome: @unchecked Sendable {
    /// Guards `results` and `offered`.
    private let lock = NSLock()
    private var results: [(any Error)?] = []
    private var offered = 0

    var errors: [(any Error)?] { lock.withLock { results } }
    var framesOffered: Int { lock.withLock { offered } }

    func completed(_ error: (any Error)?) { lock.withLock { results.append(error) } }
    func offer() { lock.withLock { offered += 1 } }
}

@Suite("What a client connection refuses to send")
struct ClientConnectionSendLimitTests {
    /// A connection whose frames are taken by a router that reports each one sent, standing in for the wire.
    private func connection(recordingInto outcome: SendOutcome) -> ClientConnection {
        let connection = ClientConnection(label: "test.send-limit")
        connection.router = { _, completion in
            outcome.offer()
            completion?(nil)
            return true
        }
        return connection
    }

    @Test func aFrameOverTheControlLimitSentWithACompletionIsRefusedWithAnErrorAndNotReportedSent() {
        let outcome = SendOutcome()
        let oversized = Frame(kind: .terminalRequest, payload: Data(count: ProtocolInfo.maxControlPayload + 1))

        connection(recordingInto: outcome).send(oversized) { outcome.completed($0) }

        #expect(outcome.framesOffered == 0, "a frame the Mac ends the session over was sent")
        #expect(outcome.errors.count == 1)
        #expect(outcome.errors.first.flatMap { $0 } is FramingError, "the refusal was reported as a send that worked")
    }

    @Test func aFrameAtTheControlLimitSentWithACompletionGoesOut() {
        let outcome = SendOutcome()
        let largest = Frame(kind: .terminalRequest, payload: Data(count: ProtocolInfo.maxControlPayload))

        connection(recordingInto: outcome).send(largest) { outcome.completed($0) }

        #expect(outcome.framesOffered == 1)
        #expect(outcome.errors.count == 1 && outcome.errors.first.flatMap { $0 } == nil)
    }

    @Test func aPreviewRequestGoesOutUpToTheSizeTheMacReads() {
        let outcome = SendOutcome()
        let largest = Frame(kind: .previewRequest, payload: Data(count: PreviewProxyLimits.maxRequestFrameBytes))

        connection(recordingInto: outcome).send(largest)

        #expect(outcome.framesOffered == 1, "a request the Mac would have read was dropped on the phone")
    }

    @Test func aPreviewRequestOverTheSizeTheMacReadsIsRefused() {
        let outcome = SendOutcome()
        let oversized = Frame(kind: .previewRequest, payload: Data(count: PreviewProxyLimits.maxRequestFrameBytes + 1))

        connection(recordingInto: outcome).send(oversized) { outcome.completed($0) }

        #expect(outcome.framesOffered == 0)
        #expect(outcome.errors.first.flatMap { $0 } is FramingError)
    }

    @Test func aFrameOverTheControlLimitSentWithoutACompletionIsDropped() {
        let outcome = SendOutcome()
        let oversized = Frame(kind: .terminalRequest, payload: Data(count: ProtocolInfo.maxControlPayload + 1))

        connection(recordingInto: outcome).send(oversized)

        #expect(outcome.framesOffered == 0)
    }
}
