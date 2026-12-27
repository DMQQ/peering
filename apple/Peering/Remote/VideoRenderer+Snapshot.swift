import Foundation
import RemoteCore

nonisolated extension VideoRenderer {
    struct Snapshot: Sendable, Equatable {
        var hasConfig = false
        var pixelWidth = 0
        var pixelHeight = 0
        var codec: VideoCodec = .h264
        var framesEnqueued = 0
        /// Every picture that arrived, drawn or not.
        var bytesReceived: Int64 = 0
        var framesDropped = 0
        var awaitingKeyframe = true
        var lastError: String?
        var configGeneration = 0
        /// The config whose first frame has reached the live layer; a hero transition waits on it before releasing the frozen snapshot. See ``onFirstFrame``.
        var readyGeneration = 0
    }
}
