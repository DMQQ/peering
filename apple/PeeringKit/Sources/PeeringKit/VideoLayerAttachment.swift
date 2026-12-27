import Foundation

/// Which display layer a stream's pictures go to, and what becomes of a picture that arrives while there is none.
///
/// The layer belongs to the screen and the stream to a session, and the two end apart: a screen can outlive the session it showed, and SwiftUI builds no new layer for one it never took down. So a stream ending leaves the attachment alone, and only a layer arriving or going away moves it.
public struct VideoLayerAttachment<Layer: Hashable & Sendable>: Sendable, Equatable {
    public enum Change: Equatable, Sendable {
        case unchanged
        /// Pictures go to this layer from now on. It was not the one being fed, so nothing of the stream is drawn on it yet.
        case attach(Layer)
        /// No layer is left, so pictures are held until one is mounted.
        case release
    }

    public enum FrameRoute: Equatable, Sendable {
        case show(on: Layer)
        case hold
        /// Held like any other, and worth a line in the log: pictures have gone undrawn for longer than a layer takes to appear.
        case holdAndReport(heldSoFar: Int)
    }

    /// A reconnect is ready before SwiftUI has built its screen, so the first pictures of a stream are held for a moment as a matter of course. Past this they are a fault.
    public static var graceBeforeReporting: TimeInterval { 2 }

    /// Oldest first; the newest is the one on screen.
    private var mounted: [Layer] = []
    private var heldSinceConfig = 0
    private var holdingSince: TimeInterval?
    private var hasReported = false

    public init() {}

    public var attached: Layer? { mounted.last }

    public mutating func mount(_ layer: Layer) -> Change {
        guard attached != layer else { return .unchanged }
        mounted.removeAll { $0 == layer }
        mounted.append(layer)
        return .attach(layer)
    }

    public mutating func unmount(_ layer: Layer) -> Change {
        let wasAttached = attached == layer
        mounted.removeAll { $0 == layer }
        guard wasAttached else { return .unchanged }
        return attached.map(Change.attach) ?? .release
    }

    public mutating func streamConfigured() {
        heldSinceConfig = 0
        holdingSince = nil
        hasReported = false
    }

    /// - Returns: the layer still showing the ended stream's last picture, which is to be cleared. It stays attached.
    public mutating func streamEnded() -> Layer? {
        streamConfigured()
        return attached
    }

    /// `now` is monotonic seconds.
    public mutating func frameArrived(at now: TimeInterval) -> FrameRoute {
        if let attached {
            holdingSince = nil
            return .show(on: attached)
        }
        heldSinceConfig += 1
        let since = holdingSince ?? now
        holdingSince = since
        guard !hasReported, now - since >= Self.graceBeforeReporting else { return .hold }
        hasReported = true
        return .holdAndReport(heldSoFar: heldSinceConfig)
    }
}
