import Foundation
import RemoteCore

/// This phone's own choices for how a Mac streams to it, sent when a session becomes ready. Capture is always full size; another choice not yet made is not sent, so a Mac's stored value is never overridden by a default nobody picked.
public struct PhoneStreamChoices {
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public var patch: HostSettings {
        HostSettings(
            captureResolution: "full",
            captureFrameRate: defaults.object(forKey: PreferenceKeys.macCaptureFrameRate) as? Int,
            captureCodec: defaults.string(forKey: PreferenceKeys.macCaptureCodec),
            screenScale: defaults.object(forKey: PreferenceKeys.macScreenScale) as? Int
        )
    }

    /// Only the stream fields and the codec: the rest belong to the Mac, which stores them itself. The codec is the Mac's too, but it is kept here so it can be picked before connecting and is sent at the next connection.
    public func remember(_ patch: HostSettings) {
        if let rate = patch.captureFrameRate { defaults.set(rate, forKey: PreferenceKeys.macCaptureFrameRate) }
        if let scale = patch.screenScale { defaults.set(scale, forKey: PreferenceKeys.macScreenScale) }
        if let codec = patch.captureCodec { defaults.set(codec, forKey: PreferenceKeys.macCaptureCodec) }
    }
}
