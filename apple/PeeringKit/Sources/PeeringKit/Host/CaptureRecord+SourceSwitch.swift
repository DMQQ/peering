import RemoteCore

extension CaptureRecord {
    /// - Parameter held: the source the pipeline holds now. A live source it no longer holds is not running, so it cannot be kept.
    public func switchDecision(
        for target: CaptureSource,
        capturability: SourceCapturability,
        pipelineHolds held: CaptureSource?,
        default fallback: CaptureSource
    ) -> SourceSwitchDecision {
        let running = live == held ? live : nil
        return SourceSwitchDecision.decide(target: target, capturability: capturability, running: running, default: fallback)
    }

    /// A choice that was refused gives way to what is running, so the next attach does not ask for it again.
    public mutating func refused(_ source: CaptureSource) {
        guard chosen == source else { return }
        if let live, live != source {
            choose(live)
        } else {
            forgetChoice()
        }
    }
}
