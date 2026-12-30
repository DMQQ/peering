import Foundation
import PeeringKit
import RemoteCore

extension VideoCoordinator {
    /// Restarts the running capture if the rate or codec asked for is no longer what it was started with. A choice made mid-session otherwise waited for the next start, by which time the phone had left and taken its choice with it.
    func applyFormatToRunningCapture() {
        lock.withLock {
            scheduleLifecycleLocked { [weak self] in
                do { try await self?.restartIfFormatChanged() } catch {
                    self?.reports.onFailure?(error as? CaptureError ?? .encodingFailed("\(error)"))
                }
            }
        }
    }

    /// On the lifecycle queue, so a start already under way has recorded its rate by now.
    private func restartIfFormatChanged() async throws {
        let (live, isWatched, rateMatches) = lock.withLock { (capture.live, !audience.isIdle, startedFrameRate == captureFrameRate) }
        guard let live, isWatched else { return }
        // A mosaic runs at the rate of its canvas, whatever was chosen.
        let formatMatches = pipeline.codec == desiredCodec() && (rateMatches || live.isMosaic)
        guard startDecision(for: live, formatMatches: formatMatches, site: .sourceSwitch).startsCapture else { return }
        try await startCapture(live, trigger: .sourceSwitch)
        pipeline.requestKeyframe()
    }
}
