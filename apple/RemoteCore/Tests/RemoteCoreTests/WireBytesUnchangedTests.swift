import Foundation
import Testing

@testable import RemoteCore

@Suite("What this build sends is what every build before it sent")
struct WireBytesUnchangedTests {
    @Test func everyCaseOfEveryWireEnumHasASampleThatEncodesToItsGoldenBytes() {
        let problems = WireSamples.sets.flatMap { $0.problems() }
        #expect(problems.isEmpty, "\(problems.joined(separator: "\n"))")
    }

    @Test func everyPayloadStructEncodesToItsGoldenBytes() {
        let problems = WirePayloadSamples.problems()
        #expect(problems.isEmpty, "\(problems.joined(separator: "\n"))")
    }

    @Test func theVersionAndTheLimitsAHandshakeComparesAreUnchanged() {
        #expect(ProtocolInfo.version == 21)
        #expect(ProtocolInfo.maxControlPayload == 64 * 1024)
        #expect(FrameDecoder.maxFrameLength == 16 * 1024 * 1024)
    }

    @Test func aFrameIsStillItsLengthItsKindAndItsPayload() {
        #expect(FrameEncoder.encode(Frame(kind: .command, payload: Data([0xAA, 0xBB]))) == Data([0, 0, 0, 3, 0x06, 0xAA, 0xBB]))
    }
}
