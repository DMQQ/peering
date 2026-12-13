import Foundation
import Testing

@testable import RemoteCore

/// The datagrams the purge drops are exactly the late-is-worthless ones, built the way the QUIC session builds them.
@Suite("Which queued datagrams are stale live data")
struct LiveDatagramTests {
    private func isLive(_ datagram: Data) -> Bool {
        datagram.withUnsafeBytes { raw in LiveDatagram.isLive(raw.bindMemory(to: UInt8.self)) }
    }

    @Test("a whole sound frame and a pointer move are live")
    func wholeLiveFrames() {
        #expect(isLive(FrameEncoder.encode(kind: .audioFrame, payload: Data(repeating: 1, count: 200))))
        #expect(isLive(FrameEncoder.encode(kind: .directCommand, payload: Data(repeating: 2, count: 20))))
    }

    @Test("every chunk of a sound frame too big for one datagram is live, parity included")
    func chunkedSound() {
        let pieces = VideoChunkEncoder.encodeWithParity(kind: .audioFrame, payload: Data(repeating: 3, count: 8192), frameID: 7, chunkSize: 1100)
        #expect(pieces.count > 2)
        for piece in pieces {
            #expect(isLive(FrameEncoder.encode(piece)), "a \(piece.kind) piece of a sound frame should be purged when late")
        }
    }

    @Test("the picture's chunks are not purged as sound")
    func chunkedPictureStays() {
        let pieces = VideoChunkEncoder.encodeWithParity(kind: .videoFrame, payload: Data(repeating: 4, count: 8192), frameID: 8, chunkSize: 1100)
        for piece in pieces {
            #expect(!isLive(FrameEncoder.encode(piece)))
        }
    }

    @Test("anything too short to carry a kind is left alone")
    func tooShort() {
        #expect(!isLive(Data([0, 0, 0, 1])))
        #expect(!isLive(Data()))
    }
}
