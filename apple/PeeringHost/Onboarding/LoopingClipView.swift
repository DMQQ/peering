import AVFoundation
import SwiftUI

/// A muted clip on repeat. Still unless it is the one playing, and while the window is inactive or with Reduce Motion on.
struct LoopingClipView: NSViewRepresentable {
    let name: String
    let isActive: Bool

    @Environment(\.controlActiveState) private var controlActiveState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeNSView(context: Context) -> ClipLayerView {
        ClipLayerView(url: Bundle.main.url(forResource: name, withExtension: "mp4"))
    }

    func updateNSView(_ view: ClipLayerView, context: Context) {
        view.setPlaying(isActive && controlActiveState != .inactive && !reduceMotion)
    }

    final class ClipLayerView: NSView {
        private let player = AVQueuePlayer()
        private var looper: AVPlayerLooper?

        init(url: URL?) {
            super.init(frame: .zero)
            player.isMuted = true
            player.preventsDisplaySleepDuringVideoPlayback = false
            if let url { looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: url)) }
            let video = AVPlayerLayer(player: player)
            video.videoGravity = .resizeAspectFill
            layer = video
            wantsLayer = true
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { nil }

        private var isWanted = false
        private var occlusion: NSObjectProtocol?

        func setPlaying(_ isPlaying: Bool) {
            isWanted = isPlaying
            apply()
        }

        /// SwiftUI says nothing when the window is closed or covered, and three decoders ran on behind it.
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let occlusion { NotificationCenter.default.removeObserver(occlusion) }
            occlusion = window.map { window in
                NotificationCenter.default.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: window, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { self?.apply() }
                }
            }
            apply()
        }

        private func apply() {
            if isWanted, window?.occlusionState.contains(.visible) == true { player.play() } else { player.pause() }
        }
    }
}
