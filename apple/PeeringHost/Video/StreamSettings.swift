import Foundation
import PeeringKit
import RemoteCore

/// The size and rate the stream is captured at: full size at sixty, or what the phone that owns them chose for the length of its session. Never written down, so the defaults are what come back.
/// Who owns and when that ends is ``StreamPreferenceOwnership``'s answer.
@MainActor
final class StreamSettings {
    struct Format: Sendable, Equatable {
        var resolution: CaptureResolution = .full
        var frameRate: CaptureFrameRate = .sixty
    }

    private var ownership = StreamPreferenceOwnership(defaults: Format())

    var resolution: CaptureResolution { ownership.format.resolution }
    var frameRate: CaptureFrameRate { ownership.format.frameRate }

    /// `server` is the generation of the server the phone is connected to. A value this Mac does not know leaves that choice as it stands. Returns whether the format changed.
    func phone(_ clientKey: Data?, of server: UInt64, chose patch: HostSettings) -> Bool {
        var wanted = ownership.format
        if let resolution = patch.captureResolution.flatMap(CaptureResolution.init(rawValue:)) { wanted.resolution = resolution }
        if let rate = patch.captureFrameRate.flatMap(CaptureFrameRate.init(rawValue:)) { wanted.frameRate = rate }
        return ownership.phone(clientKey, of: server, chose: wanted)
    }

    /// True when the choices were this phone's under this server and the defaults are back in force.
    func phoneLeft(_ clientKey: Data?, of server: UInt64) -> Bool {
        ownership.phoneLeft(clientKey, of: server)
    }

    /// True when a phone's choices were in force and the defaults are back.
    func serverStopped() -> Bool {
        ownership.serverStopped()
    }
}
