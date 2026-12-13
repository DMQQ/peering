import Foundation
import RemoteCore

/// What the video coordinator believes about its capture: the source a client chose, and the one it last started. Kept true to the pipeline, because a record naming a capture that is gone made every later attach skip the start: a start that failed after tearing down the previous capture left the old source recorded, and phones waited for a picture that never came.
public struct CaptureRecord: Sendable, Equatable {
    public private(set) var chosen: CaptureSource?
    public private(set) var running: CaptureSource?

    public init() {}

    public var hasChoice: Bool { chosen != nil }
    public var isRunning: Bool { running != nil }
    public var isShowingMosaic: Bool { running?.isMosaic ?? false }

    /// What an attach captures: the client's choice, else the Mac's default.
    public func attachTarget(default fallback: CaptureSource) -> CaptureSource {
        chosen ?? fallback
    }

    /// What a rebuild captures: the choice, else what was running, else the default.
    public func rebuildTarget(default fallback: CaptureSource) -> CaptureSource {
        chosen ?? running ?? fallback
    }

    public func startDecision(for target: CaptureSource, pipelineHolds pipelineSource: CaptureSource?, formatMatches: Bool) -> CaptureStartDecision {
        CaptureStartDecision.decide(target: target, recorded: running, running: pipelineSource, formatMatches: formatMatches)
    }

    public mutating func choose(_ source: CaptureSource) {
        chosen = source
    }

    public mutating func forgetChoice() {
        chosen = nil
    }

    public mutating func started(_ source: CaptureSource) {
        running = source
    }

    /// The capture is gone: stopped, its stream died, or its encoder failed.
    public mutating func lost() {
        running = nil
    }

    public mutating func reset() {
        chosen = nil
        running = nil
    }

    /// A start of `attempted` failed; the answer is what to start instead, or nil. A start that tore down the previous capture first leaves the record cleared. Only a start a client asked for gets a replacement, so the phone keeps a picture: the source that ran before, else `fallback` unless that is what failed. Its failed choice is forgotten in favour of what ran before. A rebuild keeps the choice, since its own retries aim at it.
    public mutating func startFailed(
        _ attempted: CaptureSource,
        trigger: HostVideoEvent.Trigger,
        pipelineCapturing: Bool,
        default fallback: CaptureSource
    ) -> CaptureSource? {
        let previous = running == attempted ? nil : running
        if !pipelineCapturing { running = nil }
        guard trigger.startsReplacementOnFailure else { return nil }
        if chosen == attempted { chosen = previous }
        guard !pipelineCapturing else { return nil }
        return previous ?? (attempted == fallback ? nil : fallback)
    }
}
