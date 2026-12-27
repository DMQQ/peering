import RemoteCore

/// What the Mac's own listing says about a source, read before anything is stopped for it.
public enum SourceCapturability: Sendable, Equatable {
    case capturable
    /// Nothing to build a capture from: an application with no window, a window that closed, a display that went.
    case notCapturable
    /// The listing could not be read or is not to be believed yet (a Mac still waking, an arrangement), so only a start can say.
    case unknown
}

/// What a request for a source does to the capture, decided before the running capture is touched. A start that finds its source missing has already stopped the previous capture, so the display is built again from nothing: asked twenty times for an application with no window, that reset the phone's decoder twice a second.
public enum SourceSwitchDecision: Sendable, Equatable {
    case switchNow
    /// Not capturable, and the running capture stays exactly as it is.
    case refuse(keeping: CaptureSource)
    /// Not capturable with nothing running to keep, so this is captured in its place.
    case fallBack(to: CaptureSource)

    /// - Parameter running: the capture that is live and that the pipeline holds, which is the only one a refusal can keep.
    public static func decide(
        target: CaptureSource,
        capturability: SourceCapturability,
        running: CaptureSource?,
        default fallback: CaptureSource
    ) -> Self {
        guard capturability == .notCapturable else { return .switchNow }
        if let running, running != target { return .refuse(keeping: running) }
        // With nothing else to show, the start is left to fail and name the reason.
        return target == fallback ? .switchNow : .fallBack(to: fallback)
    }
}
