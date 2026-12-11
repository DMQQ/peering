import Foundation
import Testing

@testable import RemoteCore

@Suite("Frames on the relay's TCP carrier")
struct RelayStreamFramesTests {
    @Test("a packet comes back whole however TCP splits the bytes")
    func roundTripsAcrossSplits() {
        let packets = [Data("first".utf8), Data(repeating: 7, count: 1350), Data()]
        let bytes = packets.map(RelayStreamFrames.frame).reduce(Data(), +)
        var decoder = RelayStreamFrames.Decoder()
        var decoded: [Data] = []
        for offset in stride(from: 0, to: bytes.count, by: 3) {
            decoded += decoder.append(bytes[offset..<min(offset + 3, bytes.count)])
        }
        #expect(decoded == packets)
    }

    @Test("a frame is its length in two big-endian bytes, then the packet")
    func frameLayout() {
        #expect(RelayStreamFrames.frame(Data([0xAA, 0xBB, 0xCC])) == Data([0x00, 0x03, 0xAA, 0xBB, 0xCC]))
    }

    @Test("an incomplete frame waits for the rest")
    func waitsForTheRest() {
        var decoder = RelayStreamFrames.Decoder()
        #expect(decoder.append(Data([0x00, 0x04, 1, 2])).isEmpty)
        #expect(decoder.append(Data([3, 4])) == [Data([1, 2, 3, 4])])
    }
}
