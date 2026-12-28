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
    /// iOS discards what the layer was showing when backgrounded, and a Mac with a still screen sends nothing, so the app returns to black until something moves (it reads as a frozen session).
    /// A surviving decoder needs the last picture handed again; a failed renderer needs a flush then a sync sample. A stream reconfigured while away is left alone: its own keyframe is coming.
    func repaintAfterForegrounding() {
        queue.async { [weak self] in
            guard let self, let renderer = self.renderer else { return }
            let (last, sync, streamIsLive) = self.lock.withLock {
                (self.lastEnqueued, self.lastKeyframeSample, self.snapshot.readyGeneration == self.snapshot.configGeneration)
            }
            let action = VideoForegroundRepaint.action(
                rendererFailed: renderer.status == .failed, hasLastFrame: last != nil, hasKeyframe: sync != nil, streamIsLive: streamIsLive
            )
            switch action {
            case .restartFromKeyframe:
                guard let sync else { return }
                videoLog.notice("the display layer was left empty by the background; restarting it from the last keyframe")
                renderer.flush()
                renderer.enqueue(sync)
                self.lock.withLock { self.snapshot.awaitingKeyframe = false }
            case .repeatLastFrame:
                if let last { renderer.enqueue(last) }
            case .nothing:
                break
            }
        }
    }

    /// The end of a session's stream: its decode state goes and its last picture is taken off the layer. The layer stays attached, since the screen it belongs to can outlive the session and SwiftUI hands no layer over twice.
    func endStream() {
        queue.async { [weak self] in
            guard let self else { return }
            // Removing the displayed image, which a plain `flush()` keeps: left on a layer that stayed up, the ended session's last frame was what the next session opened on.
            if self.attachment.streamEnded() != nil { self.displayRenderer()?.flush(removingDisplayedImage: true) }
            self.formatDescription = nil
            self.deferredKeyframe.reset()
            self.lock.withLock {
                self.snapshot = Snapshot()
                self._framesBelongTo = nil
                // A new layer must not be handed the picture of a stream that has ended.
                self.lastEnqueued = nil
                self.lastKeyframeSample = nil
                // The frozen picture and arrangement belong to this stream; a later session must not open on either.
                self._stillPicture = nil
                self._mosaicSnapshot = nil
            }
        }
    }
}
