import CryptoKit
import Crypto
import Foundation
import Network
import Security
import os

extension ClientSession {
    /// `step` is the one that makes this session ready from where its handshake stands: the Mac's hello for a paired Mac, its pairing result for a new one.
    func becomeReady(by step: ClientLifecycle.Step) {
        var heldCandidates: DirectCandidates?
        var mover: QuicDirectPath?
        var dialledThroughRelay = false
        let became = take(step) {
            let now = Self.monotonicNow()
            liveness.becameReady(at: SessionClock.instant(atSeconds: now))
            dial.reachedReady(at: now)
            picture.sessionBecameReady(at: now)
            heldCandidates = path.releaseHeldCandidates()
            mover = path.mover
            dialledThroughRelay = dial.path == .relay
        }
        guard became.wasTaken else { return }
        // Before this returns: the Mac's catalogue and wallpaper, megabytes on the control stream, are right behind the frame being handled, and the link reads the next frame the moment its handler is back.
        connection()?.limitFrames(to: nil)
        announce(became)
        if let heldCandidates { announce(heldCandidates, to: mover) }

        if lock.withLock({ options.isQuiet }) {
            // The Mac starts a picture for any QUIC session; this is the earliest the client can say it wants none.
            lock.withLock { picture.wanted(false) }
            connection()?.send(.setVideoEnabled(false))
            return
        }

        if dialledThroughRelay { emit(.video(.connecting)) }
        startPinging()
        startVideoWatch()
        sendPendingClientState()
        announceHostCandidates()
    }

    func handleReady(_ frame: Frame) {
        switch frame.kind {
        case .catalog: handleCatalog(frame)
        case .pong: reportLatency(for: frame)
        case .pathPong: lock.withLock { liveness.pathAnswered(at: SessionClock.now) }
        case .notice:
            // Decoded leniently on purpose: a notice is advisory, so a payload this build cannot
            // read costs the caption and not the connection.
            emit(.remoteNotice(try? MessageCodec.decode(NoticePayload.self, from: frame.payload)))
        case .error: handleHostError(frame)
        case .clipboardContent: handleClipboardContent(frame)
        case .wallpaper: emit(.wallpaper(frame.payload))
        case .textFocus: passOn(TextFocus.self, in: frame) { .textFocus($0) }
        case .hostSettings: passOn(HostSettings.self, in: frame) { .hostSettings($0) }
        // Lenient like a notice: an offer this build cannot read costs that file, not the connection.
        case .fileOffer: passOn(FileOffer.self, in: frame, droppedAs: "a file offer") { .fileOffer($0) }
        case .frontmostApp: passOn(FrontmostApp.self, in: frame) { .frontmostApp($0) }
        case .fieldState: passOn(FieldState.self, in: frame) { .fieldState($0) }
        // A hand on the Mac can take the pointer to another display, which reports a point outside this picture: unpinned, the phone drew its cursor off the screen.
        case .pointerReport: passOn(NormalizedPoint.self, in: frame) { .pointer($0.clamped) }
        case .terminalEvent: passOn(TerminalEvent.self, in: frame, droppedAs: "a terminal event") { .terminal($0) }
        case .previewEvent: handlePreviewEvent(frame)
        case .agentEvent: passOn(AgentEvent.self, in: frame, droppedAs: "an agent event") { .agent($0) }
        // The clipboard's chunks before the picture's: both arrive as the same frame kind, and without this guard the clipboard's pieces would be fed to the picture's assembler.
        case .videoChunk where VideoChunk.innerKind(of: frame) == .clipboardContent:
            handleClipboardChunk(frame)
        case .videoConfig, .videoFrame, .videoChunk, .audioConfig, .audioFrame:
            handleVideoFrame(frame)
        default:
            clientSessionLog.notice("ignoring unexpected \(String(describing: frame.kind), privacy: .public) on a ready session")
        }
    }

    /// Hands the owner what the Mac reported in `frame`. One this build cannot read is dropped, with a line when `name` says what was lost.
    private func passOn<Payload: Decodable>(_ type: Payload.Type, in frame: Frame, droppedAs name: String? = nil, as event: (Payload) -> Event) {
        guard let payload = read(type, in: frame, droppedAs: name) else { return }
        emit(event(payload))
    }

    /// What `frame` carries, or nil for a payload this build cannot use: a newer Mac's case or value is skipped with one line for the session, anything else is dropped with a line each time when `name` says what was lost.
    func read<Payload: Decodable>(_ type: Payload.Type, in frame: Frame, droppedAs name: String?) -> Payload? {
        var skipped: [WireSkip] = []
        do {
            let payload = try MessageCodec.decodeIfKnown(type, from: frame.payload) { skipped.append(.value($0, in: frame.kind)) }
            WireSkipLog.write(lock.withLock { skipLog.firstSightings(in: skipped) })
            return payload
        } catch {
            if let name { clientSessionLog.error("could not decode \(name, privacy: .public), so it is being dropped") }
            return nil
        }
    }

    private func handleCatalog(_ frame: Frame) {
        guard let catalog = try? MessageCodec.decode(CaptureCatalog.self, from: frame.payload) else {
            clientSessionLog.error("could not decode a capture catalog")
            return
        }
        lock.withLock { mac.listed(catalog) }
        emit(.catalog(catalog))
    }

    private func handleHostError(_ frame: Frame) {
        let payload = try? MessageCodec.decode(ErrorPayload.self, from: frame.payload)
        if payload?.code == ErrorPayload.hostStoppedCode { emit(.hostStopped) }
        fail(payload?.message ?? "The Mac reported an error.", reason: .hostReportedError)
    }

    func sendNow(_ command: RemoteCommand) {
        connection()?.send(command)
    }
}

extension ClientSession {
    /// Tells the Mac the app left or returned to the foreground, so it stops encoding for a phone iOS is about to freeze. Only once per change.
    /// Remembered when the session is not ready yet, and sent the moment it is.
    public func sendClientState(background: Bool) {
        lock.withLock { clientNotice.want(background) }
        sendPendingClientState()
    }

    func sendPendingClientState() {
        let pending = lock.withLock { () -> Bool? in
            guard let background = clientNotice.takePending(isReady: lifecycle.isReady) else { return nil }
            // The picture was stopped on purpose; the timer for "no picture" starts when it is asked back.
            if !background { picture.countSilence(from: Self.monotonicNow()) }
            return background
        }
        guard let background = pending else { return }
        connection()?.send(.clientState, ClientStatePayload(background: background))
    }
}

extension ClientSession {
    /// Hands the host the Live Activity tokens it needs to push for a suspended phone. Only once the session is ready; returns whether it went out, so the caller can try again when the session comes up.
    @discardableResult
    public func sendActivityToken(_ payload: ActivityTokenPayload) -> Bool {
        guard isReady, let connection = connection() else { return false }
        connection.send(.activityToken, payload)
        return true
    }
}

extension ClientSession {
    // MARK: - Ready

    /// Sends a command through ``CommandCoalescer``. The only path input takes, so the 120 Hz to 60 Hz rule and never dropping a `mouseUp` hold in one place.
    public func send(_ command: RemoteCommand) {
        guard isReady else { return }
        // Recorded here rather than at the call site so the wish and the command can never be sent apart.
        if case .setVideoEnabled(let enabled) = command { lock.withLock { picture.wanted(enabled) } }
        coalescer.enqueue(command)
    }

    public func selectCaptureSource(_ source: CaptureSource) {
        send(.setCaptureSource(source))
    }

    /// Sends a terminal request directly on the authenticated control stream. Unlike pointer
    /// moves, terminal bytes must never be coalesced or reordered.
    public func sendTerminal(_ request: TerminalRequest) {
        guard isReady else { return }
        connection()?.send(.terminalRequest, request)
    }

    /// Sends a request and reports when the network has taken it, or that the session was not ready.
    public func sendTerminal(_ request: TerminalRequest, completion: @escaping @Sendable (Error?) -> Void) {
        guard isReady, let connection = connection() else { return completion(ClientConnection.Failure.cancelled) }
        connection.send(.terminalRequest, request, completion: completion)
    }

    /// Sends one piece of a long transfer once `window` has room for it, and gives the room back when the network has taken it.
    /// - Throws: ``SendWindowFailure`` when an earlier piece failed or the transfer was cancelled.
    public func sendPaced(_ request: TerminalRequest, weight: Int, through window: SendWindow) async throws {
        try await window.reserve(weight)
        sendTerminal(request) { window.complete(weight, error: $0) }
    }

    /// Sends an agent chat request directly on the control stream, bypassing the coalescer: a coalesced prompt or approval would drop turns.
    /// - Returns: `false` when there was no ready connection to hand it to. `true` is not delivery.
    @discardableResult
    public func sendAgent(_ request: AgentRequest) -> Bool {
        guard isReady, let connection = connection() else { return false }
        connection.send(.agentRequest, request)
        return true
    }
}
