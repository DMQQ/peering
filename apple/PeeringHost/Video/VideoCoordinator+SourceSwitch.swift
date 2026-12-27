import Foundation
import PeeringKit
import RemoteCore
import os

extension VideoCoordinator {
    /// Records a source the moment a client asks for it, ahead of the switch that follows through the main actor. The ask in a hello used to land after the attach had read its target, so a source an earlier session left chosen was started first and the one asked for straight after: two capture starts for one attach.
    func sourceAsked(_ source: CaptureSource) {
        lock.withLock { capture.choose(source) }
    }

    /// Asked before a start, because a start that finds its source missing has already taken the running capture down and the display is then built again from nothing. A target that cannot be captured stops being the choice here.
    func switchDecision(for target: CaptureSource) async -> SourceSwitchDecision {
        let capturability = await pipeline.capturability(of: target)
        let held = pipeline.heldSource
        let decision = lock.withLock { () -> SourceSwitchDecision in
            let decision = capture.switchDecision(
                for: target, capturability: capturability, pipelineHolds: held, default: Self.defaultSource
            )
            if decision != .switchNow { capture.refused(target) }
            return decision
        }
        switch decision {
        case .switchNow:
            break
        case .refuse(let running):
            coordinatorLog.notice("""
                \(target.description, privacy: .public) has nothing to capture; \
                \(running.description, privacy: .public) stays as it is
                """)
        case .fallBack(let replacement):
            coordinatorLog.notice("""
                \(target.description, privacy: .public) has nothing to capture; \
                showing \(replacement.description, privacy: .public) instead
                """)
        }
        return decision
    }

    /// Switches to an application this Mac was asked to open once it has a window, and asks once. A switch asked for on every look stopped the running capture each time there was nothing to capture yet, and the phone's decoder was reset twice a second.
    /// - Returns: false when the application had nothing to capture by the deadline, with the picture left as it was.
    func switchOnceCapturable(_ source: CaptureSource) async throws -> Bool {
        var wait = LaunchedSourceWait(startedAt: .now)
        while true {
            let capturability = await pipeline.capturability(of: source)
            switch wait.look(capturability, at: .now) {
            case .switchNow:
                try await switchSource(source)
                return true
            case .wait:
                try? await Task.sleep(for: LaunchedSourceWait.interval)
            case .giveUp:
                return false
            }
        }
    }
}
