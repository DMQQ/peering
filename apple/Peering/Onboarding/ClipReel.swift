import AVFoundation
import SwiftUI
import os

/// A bundled clip played once, silently, over the picture that is its first frame.
struct ClipReel: UIViewRepresentable {
    let isPlaying: Bool
    let clip: URL
    /// Raised to play it again.
    var replay = 0
    /// At the end: faded away to the first frame under it, or left as it is until its page is gone.
    var fadesOut = false
    /// How long before the end `onEnd` is called, for a caller that dissolves out of a clip still moving.
    var leadOut: TimeInterval = 0
    var onProgress: (_ fraction: Double, _ length: TimeInterval) -> Void = { _, _ in }
    var onEnd: () -> Void = {}
    /// Next in line: read in ahead, so its turn does not begin with loading a file.
    var isNext = false

    func makeUIView(context: Context) -> ClipView {
        ClipView(clip: clip)
    }

    func updateUIView(_ view: ClipView, context: Context) {
        view.fadesOut = fadesOut
        view.leadOut = leadOut
        view.onProgress = onProgress
        view.onEnd = onEnd
        view.update(isPlaying: isPlaying, replay: replay, isNext: isNext)
    }
}

final class ClipView: UIView {
    override static var layerClass: AnyClass { AVPlayerLayer.self }

    private static let log = Logger(subsystem: "pl.dmq.peering", category: "clips")
    /// Long enough for a page's words and tiles to arrive: building the player under them made every one of those animations stutter.
    private static let settle: Duration = .milliseconds(1200)

    /// Long enough for a page sliding away to have left the screen.
    private static let rewindDelay: Duration = .seconds(1)

    var fadesOut = false
    var leadOut: TimeInterval = 0
    var onProgress: (_ fraction: Double, _ length: TimeInterval) -> Void = { _, _ in }
    var onEnd: () -> Void = {}

    private var ticking: Any?
    private let clip: URL
    private let player = AVPlayer()
    private var starting: Task<Void, Never>?
    private var finished: (any NSObjectProtocol)?
    private var isWanted = false
    private var hasEnded = false
    private var replay = 0
    private var isNext = false

    init(clip: URL) {
        self.clip = clip
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        player.isMuted = true
        player.allowsExternalPlayback = false
        player.preventsDisplaySleepDuringVideoPlayback = false
        (layer as? AVPlayerLayer)?.player = player
        (layer as? AVPlayerLayer)?.videoGravity = .resizeAspectFill
        finished = NotificationCenter.default.addObserver(forName: AVPlayerItem.didPlayToEndTimeNotification, object: nil, queue: .main) { [weak self] note in
            let ended = (note.object as? AVPlayerItem).map(ObjectIdentifier.init)
            MainActor.assumeIsolated { self?.finish(ended) }
        }
        ticking = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 30), queue: .main) { [weak self] time in
            MainActor.assumeIsolated { self?.tick(time.seconds) }
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    isolated deinit {
        if let finished { NotificationCenter.default.removeObserver(finished) }
        if let ticking { player.removeTimeObserver(ticking) }
    }

    func update(isPlaying: Bool, replay: Int, isNext: Bool) {
        let asksAgain = replay != self.replay
        let becameNext = isNext && !self.isNext
        self.replay = replay
        self.isNext = isNext
        guard isPlaying != isWanted || asksAgain || becameNext else { return }
        isWanted = isPlaying
        starting?.cancel()
        if asksAgain { rewind() }
        if !isPlaying, isNext, player.currentItem == nil { return loadAfterSettling() }
        // A page left behind plays on while the next dissolves over it, and only then goes back to its start.
        if !isPlaying, !fadesOut { return rewindOnceGone() }
        guard isPlaying, !hasEnded else { return player.pause() }
        guard player.currentItem == nil else { return player.play() }
        // A tap on play is answered at once; only the page's own arrival is waited out.
        loadAfterSettling(waits: !asksAgain)
    }

    private func loadAfterSettling(waits: Bool = true) {
        starting = Task { [weak self] in
            if waits { try? await Task.sleep(for: Self.settle) }
            guard !Task.isCancelled else { return }
            await self?.load()
        }
    }

    private func rewind() {
        hasEnded = false
        player.seek(to: .zero)
        UIView.animate(withDuration: 0.25) { self.alpha = 1 }
    }

    private func tick(_ seconds: Double) {
        // Before it is really moving the player reports the start over and over, and a clock set by that runs ahead and snaps back.
        guard isWanted, !hasEnded, seconds > 0, player.timeControlStatus == .playing, let item = player.currentItem else { return }
        let length = item.duration.seconds - leadOut
        guard length.isFinite, length > 0 else { return }
        onProgress(min(seconds / length, 1), length)
        guard leadOut > 0, seconds >= length else { return }
        hasEnded = true
        onEnd()
    }

    /// Out of sight by then, and the next visit starts from the top.
    private func rewindOnceGone() {
        starting = Task { [weak self] in
            try? await Task.sleep(for: Self.rewindDelay)
            guard !Task.isCancelled else { return }
            self?.player.pause()
            self?.rewind()
        }
    }

    /// The file is read before the player sees it, so the main thread never waits on it.
    private func load() async {
        let asset = AVURLAsset(url: clip)
        // A clip that will not load leaves the picture under it, which is its own first frame.
        guard (try? await asset.load(.isPlayable, .tracks, .duration)) != nil, !Task.isCancelled else { return }
        leaveOtherAudioAlone()
        player.replaceCurrentItem(with: AVPlayerItem(asset: asset))
        if isWanted { player.play() }
    }

    private func finish(_ ended: ObjectIdentifier?) {
        guard let item = player.currentItem, ObjectIdentifier(item) == ended else { return }
        // Already told, where there is a lead-out.
        guard !hasEnded else { return }
        hasEnded = true
        onEnd()
        guard fadesOut else { return }
        UIView.animate(withDuration: 0.6, delay: 0.2, options: .curveEaseInOut) {
            self.alpha = 0
        } completion: { [weak self] _ in
            // Unseen by now, and already asked again if the play button was quicker.
            if self?.hasEnded == true { self?.player.seek(to: .zero) }
        }
    }

    /// The default session interrupts music and video from other apps even for a silent clip. Anything already set is someone's sound in use and is left.
    private func leaveOtherAudioAlone() {
        let session = AVAudioSession.sharedInstance()
        guard session.category == .soloAmbient else { return }
        do {
            try session.setCategory(.ambient, options: .mixWithOthers)
        } catch {
            Self.log.error("audio category not set: \(error.localizedDescription)")
        }
    }
}
