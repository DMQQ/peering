import Foundation
import RemoteCore

/// What the lifecycle can be, what it is told and what it asks for.
extension CaptureLifecycle {
    public enum State: Sendable, Equatable {
        /// Nothing is captured and the pipeline holds nothing.
        case idle
        case starting(CaptureSource, trigger: CaptureTrigger)
        /// Running, with no picture out of it yet.
        case awaitingFirstFrame(CaptureSource)
        case capturing(CaptureSource)
        /// Dead or failed. The pipeline may still hold what died.
        case down(rebuildScheduled: Bool)
        case stopping
    }

    public enum Event: Sendable, Equatable {
        /// A client is there to watch.
        /// - Parameter mustRestart: what runs cannot serve it: another codec, or a stream gone silent without saying so.
        case viewerAttached(mustRestart: Bool)
        /// The time a new client has to name its source is over. See ``Effect/awaitChoice(token:)``.
        case choiceTimeOver(token: Int)
        /// A client named a source ahead of the switch that follows.
        case sourceNamed(CaptureSource)
        case switchAsked(CaptureSource)
        case applicationWindowsChanged(CaptureSource)
        /// - Parameter keepsCapturing: for a dropped connection, whose client may be back at once.
        case viewersLeft(keepsCapturing: Bool)
        case lingerOver(token: Int)

        case started
        /// The source has nothing to capture, seen before anything running was touched.
        case startRefused
        /// - Parameter sourceGone: the Mac no longer has the source at all.
        case startFailed(pipelineHoldsSource: Bool, sourceGone: Bool)
        case stopped

        case frameDelivered
        case captureBroke(CaptureRecoveryBudget.Cause)
        case rebuildDue(token: Int)
        /// The host stops: nothing here outlives it.
        case shutDown
    }

    public enum Effect: Sendable, Equatable {
        /// A rebuild is started from a clean stop, so nothing half dead is used again.
        case start(CaptureSource, trigger: CaptureTrigger)
        case stop
        case awaitChoice(token: Int)
        case linger(token: Int)
        case scheduleRebuild(after: TimeInterval, token: Int)
        case watchForFirstFrame(CaptureSource)
        case endFirstFrameWatch
        case requestKeyframe
        case sourceChanged(CaptureSource?)
        case rebuilt(CaptureRecoveryBudget.Report?)
        case gaveUp(attempts: Int)
        /// Frames after a give-up, so the notice that said it failed can be taken back.
        case restored
    }
}
