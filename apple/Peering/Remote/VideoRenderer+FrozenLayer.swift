import AVFoundation
import AVKit
import CoreMedia
import CoreVideo
import Foundation
import PeeringKit
import Observation
import RemoteCore
import SwiftUI
import VideoToolbox
import os

extension VideoRenderer {
    var stillPicture: CGImage? { lock.withLock { _stillPicture } }

    func displayedPicture() -> CGImage? {
        let live = lock.withLock { liveRenderer }
        guard let live, let buffer = live.displayedPixelBuffer() else { return nil }
        var image: CGImage?
        guard VTCreateCGImageFromCVPixelBuffer(buffer, options: nil, imageOut: &image) == noErr else {
            videoLog.error("could not make an image of the displayed frame")
            return nil
        }
        return image
    }

    /// Synchronous and lock-only, not `queue.async` (see ``liveRenderer``), so the snapshot is never a frame behind the tap. Returns whether there was a picture, so callers can skip the animation.
    @discardableResult
    func freezeCurrentFrame() -> Bool {
        guard let image = displayedPicture() else { return false }
        lock.withLock { _stillPicture = image }
        return true
    }

    func hold(_ image: CGImage) {
        lock.withLock { _stillPicture = image }
    }

    /// The Mac rebuilds the canvas from scratch on leaving an arrangement (about 1.25 s); this is what the frozen layer shows meanwhile. See ``SessionSurface/animateBackToMosaic()``.
    var mosaicSnapshot: CGImage? { lock.withLock { _mosaicSnapshot } }

    func rememberMosaicSnapshot() {
        lock.withLock { _mosaicSnapshot = _stillPicture }
    }

    /// Told rather than inferred: a frame carries no source name. Read by the picture trace.
    var framesBelongTo: String? {
        get { lock.withLock { _framesBelongTo } }
        set { lock.withLock { _framesBelongTo = newValue } }
    }
}
