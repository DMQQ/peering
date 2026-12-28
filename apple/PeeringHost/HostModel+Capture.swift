import Foundation
import PeeringKit

// MARK: - Capture

extension HostModel {
    /// HEVC by default: every iPhone this app runs on decodes it in hardware (true since the
    /// 2015 A9), and `VideoEncoder` falls back to H.264 itself if this Mac's GPU cannot encode it.
    static func storedCaptureCodec() -> VideoCodec {
        HostDefaults.standard.captureCodec(default: VideoCodec.hevc).value
    }

    func setCaptureCodec(_ codec: VideoCodec) {
        captureCodec = codec
        HostDefaults.standard.captureCodec(default: VideoCodec.hevc).set(codec)
        record("Codec set to \(codec.title); it applies when the next stream starts")
    }

    func applyCaptureFormat() {
        coordinator?.setCaptureFormat(resolution: streamSettings.resolution, frameRate: streamSettings.frameRate)
    }
}

extension VideoCodec: HostPreferenceValue {}
