import AVFoundation
import SwiftUI

/// The bundled clips `Landing1.mp4`, `Landing2.mp4` and so on, played silently in turn. Another file in the sequence joins it.
struct ClipReel: UIViewRepresentable {
    let isPlaying: Bool

    static let clips: [URL] = (1...).lazy
        .map { Bundle.main.url(forResource: "Landing\($0)", withExtension: "mp4") }
        .prefix { $0 != nil }
        .compactMap { $0 }

    func makeUIView(context: Context) -> ClipView {
        ClipView(clips: Self.clips)
    }

    func updateUIView(_ view: ClipView, context: Context) {
        view.setPlaying(isPlaying)
    }
}

final class ClipView: UIView {
    override static var layerClass: AnyClass { AVPlayerLayer.self }

    private let clips: [URL]
    private let player = AVPlayer()
    private var current = 0
    private var finished: (any NSObjectProtocol)?

    init(clips: [URL]) {
        self.clips = clips
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        player.isMuted = true
        player.preventsDisplaySleepDuringVideoPlayback = false
        (layer as? AVPlayerLayer)?.player = player
        (layer as? AVPlayerLayer)?.videoGravity = .resizeAspectFill
        load()
        finished = NotificationCenter.default.addObserver(forName: AVPlayerItem.didPlayToEndTimeNotification, object: nil, queue: .main) { [weak self] note in
            let ended = (note.object as? AVPlayerItem).map(ObjectIdentifier.init)
            MainActor.assumeIsolated { self?.advance(after: ended) }
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    isolated deinit {
        if let finished { NotificationCenter.default.removeObserver(finished) }
    }

    func setPlaying(_ playing: Bool) {
        if playing { player.play() } else { player.pause() }
    }

    private func load() {
        guard clips.indices.contains(current) else { return }
        player.replaceCurrentItem(with: AVPlayerItem(url: clips[current]))
    }

    private func advance(after ended: ObjectIdentifier?) {
        guard let item = player.currentItem, ObjectIdentifier(item) == ended else { return }
        current = (current + 1) % clips.count
        load()
        player.play()
    }
}
