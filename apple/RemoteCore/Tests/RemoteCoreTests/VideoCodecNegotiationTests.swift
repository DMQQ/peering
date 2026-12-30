import Foundation
import Testing

@testable import RemoteCore

@Suite("Video codec negotiation")
struct VideoCodecNegotiationTests {
    @Test func aClientWithNoListGetsTheHostsChoice() {
        #expect(VideoCodec.negotiated(preferred: .hevc, declared: nil) == .hevc)
        #expect(VideoCodec.negotiated(preferred: .hevc, declared: []) == .hevc)
    }

    @Test func aClientThatDecodesTheHostsChoiceGetsIt() {
        #expect(VideoCodec.negotiated(preferred: .hevc, declared: ["h264", "hevc"]) == .hevc)
        #expect(VideoCodec.negotiated(preferred: .h264, declared: ["HEVC", "H264"]) == .h264)
    }

    @Test func aClientThatCannotDecodeHevcGetsH264() {
        #expect(VideoCodec.negotiated(preferred: .hevc, declared: ["h264"]) == .h264)
    }

    @Test func aListOfUnknownCodecsFallsBackToH264() {
        #expect(VideoCodec.negotiated(preferred: .hevc, declared: ["av1", "vp9"]) == .h264)
    }
}
