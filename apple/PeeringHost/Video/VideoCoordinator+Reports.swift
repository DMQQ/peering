import Foundation
import RemoteCore

extension VideoCoordinator {
    /// What the coordinator tells the host. Handed over when the coordinator is made, so none of it can change under a capture thread.
    struct Reports: Sendable {
        var onStatus: (@Sendable (LocalizedStringResource) -> Void)?
        var onFailure: (@Sendable (CaptureError) -> Void)?
        /// The first picture after a failure the phone was told about.
        var onCaptureRestored: (@Sendable () -> Void)?
        /// Client coordinates to screen points for the active source.
        var onInputTransform: (@Sendable (InputTransform?) -> Void)?
        var onCatalog: (@Sendable (CaptureCatalog) -> Void)?
        var onGeometry: (@Sendable (FrameGeometry) -> Void)?
        /// What is being streamed now, or `nil` when nothing is.
        var onSourceChanged: (@Sendable (CaptureSource?) -> Void)?
    }
}
