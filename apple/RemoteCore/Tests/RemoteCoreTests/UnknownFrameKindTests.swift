import Foundation
import Testing

@testable import RemoteCore

/// A frame as a newer peer would put it on the wire, with a kind byte this build may have no name for.
func wireFrame(rawKind: UInt8, payload: Data = Data()) -> Data {
    let length = UInt32(payload.count + 1)
    return Data([UInt8(length >> 24), UInt8(length >> 16 & 0xFF), UInt8(length >> 8 & 0xFF), UInt8(length & 0xFF), rawKind]) + payload
}

@Suite("A frame of a kind this build has no name for")
struct UnknownFrameKindTests {
    private let before = Frame(kind: .textFocus, payload: Data("before".utf8))
    private let after = Frame(kind: .fieldState, payload: Data("after".utf8))
    private let newer = wireFrame(rawKind: 0x7E, payload: Data("from a newer build".utf8))

    private func drain(_ decoder: inout FrameDecoder, skipped: inout [UInt8]) throws -> [Frame] {
        var frames: [Frame] = []
        while let frame = try decoder.nextKnown(skipped: &skipped) { frames.append(frame) }
        return frames
    }

    @Test func isSteppedOverAndTheFramesEitherSideOfItAreDelivered() throws {
        var decoder = FrameDecoder()
        decoder.append(FrameEncoder.encode(before) + newer + FrameEncoder.encode(after))
        var skipped: [UInt8] = []

        #expect(try drain(&decoder, skipped: &skipped) == [before, after])
        #expect(skipped == [0x7E])
        #expect(decoder.bufferedByteCount == 0)
    }

    @Test func isSteppedOverWhenItArrivesInPieces() throws {
        var decoder = FrameDecoder()
        var skipped: [UInt8] = []
        var frames: [Frame] = []
        for byte in FrameEncoder.encode(before) + newer + newer + FrameEncoder.encode(after) {
            decoder.append(Data([byte]))
            frames += try drain(&decoder, skipped: &skipped)
        }

        #expect(frames == [before, after])
        #expect(skipped == [0x7E, 0x7E])
    }

    @Test func leavesNothingBehindWhenItIsTheLastThingSent() throws {
        var decoder = FrameDecoder()
        decoder.append(newer)
        var skipped: [UInt8] = []

        #expect(try drain(&decoder, skipped: &skipped).isEmpty)
        #expect(skipped == [0x7E])
        #expect(decoder.bufferedByteCount == 0)
    }

    @Test func isStillHeldToTheFrameLimit() {
        var decoder = FrameDecoder()
        decoder.frameLimit = 16
        decoder.append(wireFrame(rawKind: 0x7E, payload: Data(count: 64)))
        var skipped: [UInt8] = []

        #expect(throws: FramingError.frameTooLarge(declared: 65)) { _ = try decoder.nextKnown(skipped: &skipped) }
        #expect(skipped.isEmpty)
    }

    @Test func doesNotExcuseBytesThatAreNotFramesAtAll() {
        var decoder = FrameDecoder()
        decoder.append(newer + Data([0, 0, 0, 0, 0x7E]))
        var skipped: [UInt8] = []

        #expect(throws: FramingError.zeroLengthFrame) { _ = try drain(&decoder, skipped: &skipped) }
    }

    @Test func isStillRefusedByTheStrictReadThatSplitsWhatThisEndSends() {
        var decoder = FrameDecoder()
        decoder.append(newer)
        #expect(throws: FramingError.unknownKind(0x7E)) { _ = try decoder.next() }
    }

    @Test func everyKindThisBuildSendsKeepsItsNumber() {
        let numbers = MessageKind.allCases.map(\.rawValue)
        #expect(numbers == [
            0x01, 0x02, 0x03, 0x04, 0x05, 0x0E, 0x0F, 0x06, 0x07, 0x08, 0x0B, 0x0C, 0x0D, 0x09, 0x0A, 0x10, 0x11, 0x13, 0x14,
            0x15, 0x16, 0x17, 0x18, 0x19, 0x1A, 0x1B, 0x1C, 0x1D, 0x1E, 0x1F, 0x20, 0x21, 0x22, 0x23, 0x24, 0x25, 0x26, 0x27,
            0x28, 0x29, 0x2A, 0x2B, 0x2C, 0x2D, 0x2E, 0x2F,
        ])
    }
}

@Suite("A stream that carries what this build has no name for")
struct UnknownWireOnAStreamTests {
    private func arriving(_ bytes: Data, on stream: StreamID) -> Data {
        StreamFrame(stream: stream, pipe: .data(offset: 0, payload: bytes)).encoded()
    }

    @Test func deliversTheFramesEitherSideOfAnUnknownKind() throws {
        let before = Frame(kind: .textFocus, payload: Data(#"{"isEditable":true}"#.utf8))
        let after = Frame(kind: .textFocus, payload: Data(#"{"isEditable":false}"#.utf8))
        var mux = StreamMux()

        let frames = try mux.receive(
            arriving(FrameEncoder.encode(before) + wireFrame(rawKind: 0x7E, payload: Data([1, 2, 3])) + FrameEncoder.encode(after), on: .interactive),
            now: .now
        )

        #expect(frames == [before, after])
        #expect(mux.takeSkipped() == [.frameKind(0x7E)])
        #expect(mux.takeSkipped().isEmpty)
    }

    @Test func skipsACommandWithAnUnknownCaseAndDeliversTheNext() throws {
        let teleport = Frame(kind: .command, payload: Data(#"{"teleport":{"to":"mars"}}"#.utf8))
        let lock = Frame(kind: .command, payload: Data(#"{"lockScreen":{}}"#.utf8))
        var mux = StreamMux()

        let frames = try mux.receive(arriving(FrameEncoder.encode(teleport) + FrameEncoder.encode(lock), on: .interactive), now: .now)

        #expect(frames == [lock])
        let skipped = mux.takeSkipped()
        #expect(skipped.count == 1)
        guard case .value(let unknown, in: .command)? = skipped.first else {
            Issue.record("the skipped command was not noted: \(skipped)")
            return
        }
        #expect(unknown.value == "teleport")
    }

    @Test func stillThrowsOnBytesThatAreNotFrames() {
        var mux = StreamMux()
        #expect(throws: FramingError.zeroLengthFrame) {
            _ = try mux.receive(arriving(Data([0, 0, 0, 0, 1]), on: .interactive), now: .now)
        }
    }
}
