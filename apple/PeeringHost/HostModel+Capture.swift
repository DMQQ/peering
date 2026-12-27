import Foundation

// MARK: - Capture

extension HostModel {
    static let captureCodecKey = "captureCodec"

    /// HEVC by default: every iPhone this app runs on decodes it in hardware (true since the
    /// 2015 A9), and `VideoEncoder` falls back to H.264 itself if this Mac's GPU cannot encode it.
    static func storedCaptureCodec() -> VideoCodec {
        UserDefaults.standard.string(forKey: captureCodecKey).flatMap(VideoCodec.init(rawValue:)) ?? .hevc
    }

    func setCaptureCodec(_ codec: VideoCodec) {
        captureCodec = codec
        UserDefaults.standard.set(codec.rawValue, forKey: Self.captureCodecKey)
        record("Codec set to \(codec.title); it applies when the next stream starts")
    }

    func applyCaptureFormat() {
        coordinator?.setCaptureFormat(resolution: streamSettings.resolution, frameRate: streamSettings.frameRate)
    }
}
