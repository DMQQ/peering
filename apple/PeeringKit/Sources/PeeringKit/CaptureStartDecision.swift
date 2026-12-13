import Foundation
import RemoteCore

/// Whether a client's attach or source request starts a capture. The coordinator's belief and the pipeline's holding are compared here and nowhere else: a start that failed after tearing down the old capture once left the record naming a capture the pipeline no longer held, every later attach skipped the start, and the phone waited for a picture that never came.
public enum CaptureStartDecision: Sendable, Equatable {
    case start
    case alreadyCapturing
    /// The record names the target as live but the pipeline does not hold it, so the capture is started again.
    case restartWedged

    /// - Parameters:
    ///   - live: ``CaptureRecord/live``, the source last started and not since lost.
    ///   - held: the source the pipeline holds now, which stays set behind a stream that died.
    ///   - formatMatches: false when the capture must be rebuilt anyway, such as a codec change.
    public static func decide(target: CaptureSource, live: CaptureSource?, held: CaptureSource?, formatMatches: Bool) -> Self {
        guard live == target, formatMatches else { return .start }
        return held == target ? .alreadyCapturing : .restartWedged
    }

    public var startsCapture: Bool { self != .alreadyCapturing }
}
