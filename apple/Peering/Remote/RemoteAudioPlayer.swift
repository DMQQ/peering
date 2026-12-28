@preconcurrency import AVFoundation
import Foundation
import os
import PeeringKit
import RemoteCore

private nonisolated let audioLog = Logger(subsystem: "pl.dmq.peering", category: "audio")

/// Its frames come on the network queue, so the sound does not wait behind the main actor; building it and everything that starts, stops or mutes the engine stay the main actor's.
nonisolated final class RemoteAudioPlayer: @unchecked Sendable {
    private let engine = AVAudioEngine()
    private let playerNode = AVAudioPlayerNode()
    private let format: AVAudioFormat
    private let channelCount: Int
    /// Every call on the player node goes through this queue, and ``playout`` is touched only on it: "ran dry, pause" from a finished frame and "primed, play" from an arriving one must not cross, or the player is left paused with sound queued.
    private let playoutQueue = DispatchQueue(label: "pl.dmq.peering.audio-playout")
    private var playout = AudioPlayout()
    /// Guards `muted`, which the main actor writes and ``enqueue(_:)`` reads on the network queue.
    private let mutedLock = NSLock()
    private var muted = true

    @MainActor
    init?(config: AudioStreamConfig) {
        guard config.codec == .pcmFloat32,
              config.sampleRate.isFinite,
              (8_000...384_000).contains(config.sampleRate),
              (1...32).contains(config.channelCount),
              let fmt = AVAudioFormat(
                  commonFormat: .pcmFormatFloat32,
                  sampleRate: config.sampleRate,
                  channels: AVAudioChannelCount(config.channelCount),
                  interleaved: false
              )
        else { return nil }
        self.format = fmt
        self.channelCount = config.channelCount

        engine.attach(playerNode)
        engine.connect(playerNode, to: engine.mainMixerNode, format: fmt)
        // Silent until told otherwise: a player built at full volume let a note out in the moment before the mute was applied.
        engine.mainMixerNode.outputVolume = 0

        do {
            // Same category, mode and options as ``SessionAudio``, and not set again when they already hold: a second, different configuration is a route change to every other app playing, and YouTube Music paused for it.
            let session = AVAudioSession.sharedInstance()
            if session.category != .playback || session.mode != .moviePlayback || !session.categoryOptions.contains(.mixWithOthers) {
                try session.setCategory(.playback, mode: .moviePlayback, options: .mixWithOthers)
            }
            try session.setActive(true)
            // Not started here: it starts with the first unmute (see ``isMuted``), since a running engine renders silence on its own thread.
            engine.prepare()
            // Taking the microphone for dictation reroutes the session, which stops an engine without telling anyone: the sound stayed gone until the next connection.
            configurationObserver = NotificationCenter.default.addObserver(
                forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
            ) { [weak self] _ in MainActor.assumeIsolated { self?.resumeAfterRouteChange() } }
        } catch {
            Analytics.failed(error, in: .audio)
            audioLog.error("could not start the audio engine: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    /// Written once, as the player is built.
    private var configurationObserver: NSObjectProtocol?

    @MainActor
    private func resumeAfterRouteChange() {
        // The route change stopped the player and flushed what it held.
        playoutQueue.async { self.playout.reset() }
        guard !isMuted else { return }
        startPlaying()
    }

    @MainActor
    private func startPlaying() {
        guard !engine.isRunning else { return }
        do {
            try AVAudioSession.sharedInstance().setActive(true)
            try engine.start()
            engine.mainMixerNode.outputVolume = 1
            // Not `play()`: the player starts once enough sound is queued. See ``AudioPlayout``.
        } catch {
            Analytics.failed(error, in: .audio)
            audioLog.error("could not start the audio engine: \(error.localizedDescription, privacy: .public)")
        }
    }

    deinit {
        if let configurationObserver { NotificationCenter.default.removeObserver(configurationObserver) }
        playerNode.stop()
        engine.stop()
    }

    /// The sound that prompted it: macOS plays its alert, the "woop", when a chord it was
    /// given leads nowhere, such as going back through a history that has nothing in it. An
    /// injected ⌘[ is a real key press and gets the real alert, and then the phone plays it back
    /// at the person who pressed it. There is no way to ask macOS not to, so the way out is to
    /// stop playing what it says.
    /// Muting pauses the engine rather than turning it down: at zero volume it still rendered silence for the whole session, a steady cost on a thread of its own.
    @MainActor var isMuted: Bool {
        get { isMutedNow }
        set {
            let changed = mutedLock.withLock { () -> Bool in
                defer { muted = newValue }
                return muted != newValue
            }
            guard changed else { return }
            if newValue {
                engine.mainMixerNode.outputVolume = 0
                playoutQueue.sync {
                    playerNode.stop()
                    playout.reset()
                }
                engine.pause()
            } else {
                startPlaying()
            }
        }
    }

    private var isMutedNow: Bool { mutedLock.withLock { muted } }

    func enqueue(_ frame: EncodedAudioFrame) {
        // Nothing is scheduled while muted, so nothing stale can play when the engine restarts or the mute lifts.
        guard !isMutedNow else { return }
        let (sampleValues, sampleOverflow) = frame.sampleCount.multipliedReportingOverflow(by: channelCount)
        let (expectedBytes, byteOverflow) = sampleValues.multipliedReportingOverflow(by: MemoryLayout<Float>.size)
        guard frame.channelCount == channelCount,
              frame.sampleCount > 0,
              !sampleOverflow,
              !byteOverflow,
              frame.samples.count == expectedBytes
        else { return }
        let frameCount = AVAudioFrameCount(frame.sampleCount)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount)
        else { return }
        buffer.frameLength = frameCount

        // De-interleave: input is L0 R0 L1 R1 …, AVAudioPCMBuffer expects channel planes.
        frame.samples.withUnsafeBytes { raw in
            let floats = raw.bindMemory(to: Float.self)
            for ch in 0..<channelCount {
                guard let plane = buffer.floatChannelData?[ch] else { continue }
                for i in 0..<Int(frameCount) {
                    let idx = i * channelCount + ch
                    plane[i] = idx < floats.count ? floats[idx] : 0
                }
            }
        }

        schedule(buffer, lasting: Double(frameCount) / format.sampleRate)
    }

    private func schedule(_ buffer: AVAudioPCMBuffer, lasting seconds: Double) {
        playoutQueue.async { [self] in
            // A paused or stopping engine would throw on `play()`; a frame then is one that would have played into the mute anyway.
            guard engine.isRunning else { return }
            let decision = playout.arrived(lasting: seconds)
            guard decision != .drop else { return }
            let generation = playout.generation
            playerNode.scheduleBuffer(buffer, completionCallbackType: .dataPlayedBack) { [weak self] _ in
                self?.finished(lasting: seconds, generation: generation)
            }
            if decision == .scheduleAndStart { playerNode.play() }
        }
    }

    private func finished(lasting seconds: Double, generation: Int) {
        playoutQueue.async { [self] in
            guard playout.played(lasting: seconds, generation: generation) else { return }
            playerNode.pause()
            audioLog.debug("audio ran dry (\(self.playout.underruns, privacy: .public) so far, \(self.playout.dropped, privacy: .public) frames dropped past the ceiling); waiting to refill")
        }
    }
}
