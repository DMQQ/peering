import Foundation
import PeeringKit
import RemoteCore
import os

/// What capture code tells the app around it. The host installs them at launch; a probe that compiles this folder leaves them empty.
enum CaptureHostHooks {
    private struct Handlers {
        var failure: (@Sendable (Error) -> Void)?
        var encoderRestarted: (@Sendable () -> Void)?
        var keyframe: (@Sendable (HostVideoEvent.KeyframeOutcome, CaptureSource?) -> Void)?
    }

    private static let handlers = OSAllocatedUnfairLock(initialState: Handlers())

    static func install(
        failure: @escaping @Sendable (Error) -> Void,
        encoderRestarted: @escaping @Sendable () -> Void,
        keyframe: @escaping @Sendable (HostVideoEvent.KeyframeOutcome, CaptureSource?) -> Void
    ) {
        handlers.withLock { $0 = Handlers(failure: failure, encoderRestarted: encoderRestarted, keyframe: keyframe) }
    }

    static func reportFailure(_ error: Error) {
        let handler = handlers.withLock { $0.failure }
        handler?(error)
    }

    static func noteEncoderRestart() {
        let handler = handlers.withLock { $0.encoderRestarted }
        handler?()
    }

    /// A keyframe ask that no encoder could answer, or that needed a nudge to produce a frame.
    static func reportKeyframe(_ outcome: HostVideoEvent.KeyframeOutcome, source: CaptureSource?) {
        let handler = handlers.withLock { $0.keyframe }
        handler?(outcome, source)
    }
}
