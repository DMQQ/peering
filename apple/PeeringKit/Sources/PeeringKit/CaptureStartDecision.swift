import Foundation
import RemoteCore

/// Whether a client's attach or source request starts a capture. The coordinator records the source it started, and a start that failed after tearing down the old capture left that record naming a capture the pipeline no longer holds: every later attach then skipped the start and the phone waited for a picture that never came.
public enum CaptureStartDecision: Sendable, Equatable {
    case start
    case alreadyCapturing
    /// The record names the target but the pipeline holds nothing, so the capture is started again.
    case restartWedged

    /// - Parameters:
    ///   - recorded: the source the coordinator last started.
    ///   - running: the source the pipeline holds now.
    ///   - formatMatches: false when the capture must be rebuilt anyway, such as a codec change.
    public static func decide(target: CaptureSource, recorded: CaptureSource?, running: CaptureSource?, formatMatches: Bool) -> Self {
        guard recorded == target, formatMatches else { return .start }
        return running == nil ? .restartWedged : .alreadyCapturing
    }

    public var startsCapture: Bool { self != .alreadyCapturing }
}
