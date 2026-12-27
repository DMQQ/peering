import Foundation
import Testing

@testable import RemoteCore

@Suite("Video over the control channel")
struct VideoChunkTests {
    private func payload(bytes: Int) -> Data {
        Data((0..<bytes).map { UInt8(truncatingIfNeeded: $0 &* 31 &+ 7) })
    }

    /// Only chunk frames reach the reassembler; a whole frame is not a header.
    private func feed(_ frames: [Frame], into reassembler: inout VideoChunkReassembler) throws -> Frame? {
        var result: Frame?
        for frame in frames where frame.kind != .videoChunk {
            result = frame
        }
        for frame in frames where frame.kind == .videoChunk {
            if let whole = try reassembler.ingest(frame) { result = whole }
        }
        return result
    }

    @Test("a payload that fits a control message travels as itself")
    func smallPayloadIsNotChunked() {
        let frames = VideoChunkEncoder.encode(
            kind: .videoFrame,
            payload: payload(bytes: 900),
            frameID: 1
        )

        #expect(frames.count == 1)
        #expect(frames[0].kind == .videoFrame)
        #expect(frames[0].payload == payload(bytes: 900))
    }

    @Test("a large payload is cut up and comes back byte for byte")
    func largePayloadRoundTrips() throws {
        let original = payload(bytes: 200_000)
        let frames = VideoChunkEncoder.encode(kind: .videoFrame, payload: original, frameID: 7)

        #expect(frames.count == 13)

        var reassembler = VideoChunkReassembler()
        let whole = try feed(frames, into: &reassembler)

        #expect(whole?.kind == .videoFrame)
        #expect(whole?.payload == original)
    }

    @Test("no chunk is anywhere near the control channel's payload cap")
    func chunksFitTheControlCap() {
        let frames = VideoChunkEncoder.encode(
            kind: .videoFrame,
            payload: payload(bytes: 300_000),
            frameID: 2
        )

        for frame in frames {
            #expect(FrameEncoder.encode(frame).count <= ProtocolInfo.maxControlPayload)
        }
    }

    @Test("the pieces may arrive in any order")
    func chunksReassembleOutOfOrder() throws {
        let original = payload(bytes: 70_000)
        var frames = VideoChunkEncoder.encode(kind: .videoFrame, payload: original, frameID: 3)
        frames.reverse()

        var reassembler = VideoChunkReassembler()
        let whole = try feed(frames, into: &reassembler)

        #expect(whole?.payload == original)
    }

    /// A newer frame's piece abandons whatever was being assembled, so a lost chunk cannot wedge the picture.
    @Test("a lost chunk costs one picture and not the next one")
    func lostChunkDoesNotWedgeTheStream() throws {
        var reassembler = VideoChunkReassembler()

        let first = VideoChunkEncoder.encode(kind: .videoFrame, payload: payload(bytes: 80_000), frameID: 10)
        #expect(try feed(Array(first.dropLast()), into: &reassembler) == nil)

        let second = VideoChunkEncoder.encode(kind: .videoFrame, payload: payload(bytes: 1000), frameID: 11)
        let whole = try feed(second, into: &reassembler)

        #expect(whole?.payload == payload(bytes: 1000))
    }

    @Test("a chunk that arrives twice is not appended twice")
    func duplicateChunkIsIgnored() throws {
        let original = payload(bytes: 40_000)
        var frames = VideoChunkEncoder.encode(kind: .videoFrame, payload: original, frameID: 4)
        frames.insert(frames[0], at: 0)

        var reassembler = VideoChunkReassembler()
        let whole = try feed(frames, into: &reassembler)

        #expect(whole?.payload == original)
    }

    @Test("a truncated header is refused rather than guessed at")
    func truncatedHeaderThrows() {
        var reassembler = VideoChunkReassembler()
        let short = Frame(kind: .videoChunk, payload: Data([0x0A, 0, 0]))

        #expect(throws: VideoChunkError.truncatedHeader(have: 3, need: VideoChunk.headerSize)) {
            _ = try reassembler.ingest(short)
        }
    }

    @Test("a chunk of a chunk is refused")
    func nestedChunkThrows() {
        var reassembler = VideoChunkReassembler()
        let nested = Frame(
            kind: .videoChunk,
            payload: Data([MessageKind.videoChunk.rawValue, 0, 0, 0, 1, 0, 0, 0, 1])
        )

        #expect(throws: VideoChunkError.nestedChunk) {
            _ = try reassembler.ingest(nested)
        }
    }

    @Test("a chunk numbered outside its own count is refused")
    func outOfRangeChunkThrows() {
        var reassembler = VideoChunkReassembler()
        // index 3 of a set of 2, which cannot be a real piece of anything.
        let impossible = Frame(
            kind: .videoChunk,
            payload: Data([MessageKind.videoFrame.rawValue, 0, 0, 0, 1, 0, 3, 0, 2])
        )

        #expect(throws: VideoChunkError.chunkOutOfRange(index: 3, count: 2)) {
            _ = try reassembler.ingest(impossible)
        }
    }

    @Test("a chunk larger than the format allows is refused")
    func oversizedChunkThrows() {
        var payload = Data([MessageKind.videoFrame.rawValue, 0, 0, 0, 1, 0, 0, 0, 1])
        payload.append(Data(repeating: 0, count: VideoChunk.maxPayload + 1))

        var reassembler = VideoChunkReassembler()
        #expect(throws: VideoChunkError.oversizedChunk(bytes: VideoChunk.maxPayload + 1)) {
            _ = try reassembler.ingest(Frame(kind: .videoChunk, payload: payload))
        }
    }

    @Test("a frame too large to hold is abandoned, and the next one is not")
    func oversizedFrameIsAbandoned() throws {
        var reassembler = VideoChunkReassembler()
        let enormous = payload(bytes: VideoChunk.maxReassembledPayload + VideoChunk.maxPayload)
        let notWhole = try feed(
            VideoChunkEncoder.encode(kind: .videoFrame, payload: enormous, frameID: 20),
            into: &reassembler
        )
        #expect(notWhole == nil)

        let next = VideoChunkEncoder.encode(kind: .videoFrame, payload: payload(bytes: 200), frameID: 21)
        #expect(try feed(next, into: &reassembler)?.payload == payload(bytes: 200))
    }
}
