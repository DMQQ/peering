import AVFoundation
import Foundation
import PeeringKit
import RemoteCore
import os

nonisolated extension VideoRenderer {
    /// A display layer that still exists, under the number it was mounted with. Weak: see ``renderer``.
    struct MountedLayer {
        let number: Int
        weak var renderer: AVSampleBufferVideoRenderer?
    }

    /// `AVSampleBufferDisplayLayer` is not Sendable; it is marked as a transfer here, its only thread crossing, because `sampleBufferRenderer` is safe to enqueue into from a background thread.
    @MainActor
    func attach(_ layer: AVSampleBufferDisplayLayer) {
        // The renderer, not the layer: the layer's own `enqueue`/`flush` are deprecated. Read on the main actor since the property is main-actor isolated.
        nonisolated(unsafe) let renderer = layer.sampleBufferRenderer
        queue.async { [weak self] in
            guard let self else { return }
            self.mountCount += 1
            self.mountedLayers.append(MountedLayer(number: self.mountCount, renderer: renderer))
            videoLog.notice("display layer \(self.mountCount, privacy: .public) mounted, \(self.mountedLayers.count, privacy: .public) held")
            self.apply(self.attachment.mount(self.mountCount))
        }
    }

    /// The layer to enqueue on now, nil while none exists. Looked up on every use rather than trusted to SwiftUI's callbacks: a screen taken down and brought back was given neither a `dismantleUIView` nor a second `makeUIView`. Runs on the queue.
    func displayRenderer() -> AVSampleBufferVideoRenderer? {
        let gone = mountedLayers.filter { $0.renderer == nil }.map(\.number)
        guard !gone.isEmpty else { return renderer }
        mountedLayers.removeAll { gone.contains($0.number) }
        for number in gone {
            videoLog.notice("display layer \(number, privacy: .public) is gone, \(self.mountedLayers.count, privacy: .public) left")
            apply(attachment.unmount(number))
        }
        return renderer
    }

    private func apply(_ change: VideoLayerAttachment<Int>.Change) {
        switch change {
        case .unchanged:
            break
        case .attach(let number):
            guard let renderer = mountedLayers.first(where: { $0.number == number })?.renderer else { return }
            if number != mountCount {
                videoLog.notice("the display layer the picture was on is gone; drawing on the one mounted before it")
            }
            videoLog.notice("drawing on display layer \(number, privacy: .public)")
            adopt(renderer)
        case .release:
            videoLog.notice("no display layer left to draw on")
            if let failureObserver { NotificationCenter.default.removeObserver(failureObserver) }
            failureObserver = nil
        }
    }

    private func adopt(_ renderer: AVSampleBufferVideoRenderer) {
        self.renderer = renderer
        lock.withLock { liveRenderer = renderer }
        observeFailures(of: renderer)
        guard let replay = deferredKeyframe.take(), let format = formatDescription else {
            repaintNewLayer(renderer)
            return
        }
        enqueue(replay.frame, on: renderer, format: format)
        guard replay.missedLaterFrames else { return }
        // The keyframe is shown, but the deltas that followed it are gone, so the next ones must wait for a fresh keyframe.
        let ask = lock.withLock {
            snapshot.awaitingKeyframe = true
            return _onNeedsKeyframe
        }
        Task { @MainActor in ask?() }
    }

    /// A failed layer draws the system's yellow warning triangle over black, and recovery in ``enqueue(_:on:format:)`` only runs when another frame arrives, which a still Mac never sends. So the failure itself triggers the flush and the ask for a keyframe.
    private func observeFailures(of renderer: AVSampleBufferVideoRenderer) {
        if let failureObserver { NotificationCenter.default.removeObserver(failureObserver) }
        failureObserver = NotificationCenter.default.addObserver(
            forName: AVSampleBufferVideoRenderer.didFailToDecodeNotification, object: renderer, queue: nil
        ) { [weak self, weak renderer] _ in
            guard let self, let renderer else { return }
            self.queue.async {
                guard self.renderer === renderer else { return }
                let error = renderer.error as NSError?
                videoLog.notice("renderer failed to decode at frame \(self.framesSinceConfig, privacy: .public) of this stream; flushing and asking for a keyframe · \(error.map { "\($0.domain) \($0.code)" } ?? "no error", privacy: .public)")
                renderer.flush()
                let failure = renderer.error?.localizedDescription
                self.lock.withLock {
                    self._decodeFailures += 1
                    self.snapshot.awaitingKeyframe = true
                    self.snapshot.lastError = failure
                }
                self.askForKeyframeIfDue()
            }
        }
    }

    /// A layer attached while a stream is already running starts empty, and a Mac with a still screen sends nothing until something moves, so it would stay black. It is given the last keyframe at once, and a fresh keyframe is asked for because the deltas since are not in it. Runs on the queue.
    private func repaintNewLayer(_ renderer: AVSampleBufferVideoRenderer) {
        let (keyframe, streamIsLive) = lock.withLock {
            (lastKeyframeSample, snapshot.readyGeneration == snapshot.configGeneration)
        }
        guard let keyframe,
              VideoLayerReattach.action(hasKeyframe: true, streamIsLive: streamIsLive) == .showKeyframeAndAskForFresh
        else { return }
        renderer.enqueue(keyframe)
        let ask = lock.withLock {
            snapshot.awaitingKeyframe = true
            return _onNeedsKeyframe
        }
        Task { @MainActor in ask?() }
    }
}
