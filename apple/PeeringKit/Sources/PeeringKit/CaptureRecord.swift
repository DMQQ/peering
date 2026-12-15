import Foundation
import RemoteCore

/// What the video coordinator believes about its capture: the source a client chose, and the one it last started that has not been lost since. A belief, deliberately apart from what ``CaptureStartDecision`` calls the pipeline's held source: a stream that died stays held until the next stop, and a start under way or a rebuild's stop changes the holding first. See ``live``.
public struct CaptureRecord: Sendable, Equatable {
    public private(set) var chosen: CaptureSource?
    /// The source last started successfully and not since reported lost. Cleared by a dead stream while the pipeline still holds it, so an attach starts it again; kept across a rebuild's stop and a failed start's teardown, so there is something to rebuild and fall back to.
    public private(set) var live: CaptureSource?

    public init() {}

    public var hasChoice: Bool { chosen != nil }
    public var isLive: Bool { live != nil }
    public var isShowingMosaic: Bool { live?.isMosaic ?? false }

    /// What an attach captures: the client's choice, else the Mac's default.
    public func attachTarget(default fallback: CaptureSource) -> CaptureSource {
        chosen ?? fallback
    }

    /// What a rebuild captures: the choice, else what was live, else the default.
    public func rebuildTarget(default fallback: CaptureSource) -> CaptureSource {
        chosen ?? live ?? fallback
    }

    public func startDecision(for target: CaptureSource, pipelineHolds held: CaptureSource?, formatMatches: Bool) -> CaptureStartDecision {
        CaptureStartDecision.decide(target: target, live: live, held: held, formatMatches: formatMatches)
    }

    public mutating func choose(_ source: CaptureSource) {
        chosen = source
    }

    public mutating func forgetChoice() {
        chosen = nil
    }

    public mutating func started(_ source: CaptureSource) {
        live = source
    }

    /// The capture is gone: stopped, its stream died, or its encoder failed.
    public mutating func lost() {
        live = nil
    }

    public mutating func reset() {
        chosen = nil
        live = nil
    }

    /// A start of `attempted` failed; the answer is what to start instead, or nil. A start that tore down the previous capture first leaves the record cleared. Only a start a client asked for gets a replacement, so the phone keeps a picture: the source that ran before, else `fallback` unless that is what failed. Its failed choice is forgotten in favour of what ran before. A rebuild keeps the choice, since its own retries aim at it, unless the window or app it aims at has gone.
    /// - Parameter sourceGone: the Mac no longer has `attempted` at all, as when its window closed or its app quit.
    public mutating func startFailed(
        _ attempted: CaptureSource,
        trigger: CaptureTrigger,
        pipelineHoldsSource: Bool,
        sourceGone: Bool = false,
        default fallback: CaptureSource
    ) -> CaptureSource? {
        let previous = live == attempted ? nil : live
        if !pipelineHoldsSource { live = nil }
        if trigger == .rebuild, sourceGone, attempted.canClose {
            // Retried, the closed window failed for a minute while the phone showed its last frame.
            if chosen == attempted { chosen = nil }
            return pipelineHoldsSource || attempted == fallback ? nil : fallback
        }
        guard trigger.startsReplacementOnFailure else { return nil }
        if chosen == attempted { chosen = previous }
        guard !pipelineHoldsSource else { return nil }
        return previous ?? (attempted == fallback ? nil : fallback)
    }
}

private extension CaptureSource {
    /// A source that can stop existing while the Mac runs. A display that goes has its own notice; an arrangement thins itself.
    var canClose: Bool {
        switch self {
        case .window, .application: true
        case .display, .mosaic: false
        }
    }
}
