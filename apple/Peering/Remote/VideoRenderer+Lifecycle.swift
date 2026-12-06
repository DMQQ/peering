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
            let (last, sync, generation) = self.lock.withLock {
                (self.lastEnqueued, self.lastKeyframeSample, self.snapshot.configGeneration)
            }

            if renderer.status == .failed {
                guard let sync, self.lock.withLock({ self.snapshot.readyGeneration }) == generation else { return }
                videoLog.notice("the display layer was left empty by the background; restarting it from the last keyframe")
                renderer.flush()
                renderer.enqueue(sync)
                self.lock.withLock { self.snapshot.awaitingKeyframe = false }
            } else if let last {
                renderer.enqueue(last)
            }
        }
    }

    func reset() {
        queue.async { [weak self] in
            guard let self else { return }
            self.renderer?.flush()
            self.formatDescription = nil
            self.deferredKeyframe.reset()
            self.lock.withLock {
                self.snapshot = Snapshot()
                self._framesBelongTo = nil
                // A new layer must not be handed the picture of a stream that has ended.
                self.lastEnqueued = nil
                self.lastKeyframeSample = nil
            }
        }
    }

    /// Unlike `reset()`, which keeps the renderer for source switches, this ends the attachment so a finished session does not retain decoder resources.
    func detach() {
        queue.async { [weak self] in
            guard let self else { return }
            self.renderer?.flush()
            self.renderer = nil
            if let failureObserver = self.failureObserver { NotificationCenter.default.removeObserver(failureObserver) }
            self.failureObserver = nil
            self.formatDescription = nil
            self.deferredKeyframe.reset()
            self.lock.withLock {
                self.snapshot = Snapshot()
                self._framesBelongTo = nil
                self.lastEnqueued = nil
                self.lastKeyframeSample = nil
                // The frozen picture and arrangement belong to this stream; a later session must not open on either.
                self.liveRenderer = nil
                self._stillPicture = nil
                self._mosaicSnapshot = nil
            }
        }
    }
}
