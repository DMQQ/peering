import CryptoKit
import Foundation
import PeeringKit
import Network
import RemoteCore
import Security
import os

extension HostSession {
    /// - Parameter assembled: whether this frame was put back together from chunks on this end.
    func handleCommand(_ frame: Frame, assembled: Bool = false) throws {
        switch frame.kind {
        case .command: try handleRemoteCommand(frame, assembled: assembled)
        case .videoChunk: try handleChunkedPayload(frame)
        case .stream: streams?.receive(frame.payload)
        case .ping:
            connection.send(Frame(kind: .pong, payload: frame.payload))
            notePingGap()
        case .pathPing: connection.send(Frame(kind: .pathPong, payload: frame.payload))
        case .directCandidates: try handleDirectCandidates(frame)
        case .terminalRequest: try handleTerminalRequest(frame)
        case .agentRequest: try handleAgentRequest(frame)
        case .previewRequest: try handlePreviewRequest(frame)
        case .videoTransport: try handleVideoTransport(frame)
        case .clientState: try handleClientState(frame)
        case .activityToken: try handleActivityToken(frame)
        case .videoKeyRequest: try handleVideoKeyRequest(frame)
        case .unpair: emit(.unpairRequested(clientID: clientID))
        case .goodbye:
            // Not `cancel()`: that marks the end as the Mac's own, and this one is the phone's.
            saidGoodbye = true
            connection.cancel()
        default:
            throw SessionError.unexpectedMessage(frame.kind)
        }
    }

    private func handleRemoteCommand(_ frame: Frame, assembled: Bool) throws {
        // Reassembled from chunks on this end, so it is allowed to be larger than one message.
        if !assembled { try requireFits(frame, as: .command) }
        if clipboardHold.hold((frame, assembled)) { return }
        guard let command = try read(RemoteCommand.self, from: frame, as: .command) else { return }
        switch HostCommandRoute(command) {
        case .session(let own):
            answer(own)
        case .hostSettings, .capture, .model, .input:
            heldInput.observe(command)
            onCommand?(command)
        }
    }

    private func handleDirectCandidates(_ frame: Frame) throws {
        try requireFits(frame, as: .directCandidates)
        // Advisory: an announcement that does not decode leaves the session as it was.
        if let candidates = try? MessageCodec.decode(DirectCandidates.self, from: frame.payload) {
            connection.phoneAnnounced(candidates)
        }
    }

    private func handleTerminalRequest(_ frame: Frame) throws {
        guard let request = try readControl(TerminalRequest.self, from: frame, as: .terminalRequest) else { return }
        onTerminalRequest?(request) { [weak self] event in
            self?.sendTerminalEvent(event)
        }
    }

    private func handleAgentRequest(_ frame: Frame) throws {
        guard let request = try readControl(AgentRequest.self, from: frame, as: .agentRequest) else { return }
        onAgentRequest?(request) { [weak self] event in
            self?.sendAgentEvent(event)
        }
    }

    private func handlePreviewRequest(_ frame: Frame) throws {
        guard let command = try readControl(PreviewProxyCommand.self, from: frame, as: .previewRequest, limit: PreviewProxyLimits.maxRequestFrameBytes) else { return }
        onPreviewRequest?(command) { [weak self] event in
            self?.sendPreviewEvent(event)
        }
    }

    private func handleVideoTransport(_ frame: Frame) throws {
        guard let request = try readControl(VideoTransportRequest.self, from: frame, as: .videoTransport) else { return }
        onVideoTransportRequest?(request)
    }

    private func handleVideoKeyRequest(_ frame: Frame) throws {
        try requireFits(frame, as: .videoKeyRequest)
        guard let secret = onVideoKeyRequest?() else { return }
        send(MessageKind.videoKey, VideoKeyGrant(secret: secret))
    }

    private func handleClientState(_ frame: Frame) throws {
        let state = try decodeControl(ClientStatePayload.self, from: frame, as: .clientState)
        hostSessionLog.notice("client \(state.background ? "left" : "returned to", privacy: .public) the foreground")
        perform(pictureState.clientBackground(state.background))
        onClientBackground?(state.background)
        deliverWhatWasHeld(for: state.background)
    }

    private func handleActivityToken(_ frame: Frame) throws {
        guard let tokens = try readControl(ActivityTokenPayload.self, from: frame, as: .activityToken) else { return }
        let plausible = [tokens.pushToken, tokens.pushToStartToken].compactMap { $0 }.allSatisfy(LiveActivityPushSupport.isPlausible)
        guard plausible else {
            hostSessionLog.notice("ignored a Live Activity token that is not hex")
            return
        }
        onActivityToken?(tokens)
    }

    private func answer(_ command: HostCommandRoute.SessionCommand) {
        switch command {
        case .requestClipboard:
            requestClipboard()
        case .receiveClipboard(let payload):
            receiveClipboard(payload)
        case .setVideoEnabled(let enabled):
            perform(pictureState.pictureRequested(enabled))
        }
    }

    private func requestClipboard() {
        guard let onRequestClipboard else {
            sendClipboard(.text(""))
            return
        }
        onRequestClipboard { [weak self] payload in
            guard let self else { return }
            connection.onQueue { [weak self] in self?.sendClipboard(payload ?? .text("")) }
        }
    }

    private func receiveClipboard(_ payload: ClipboardPayload) {
        guard let onReceiveClipboard else { return }
        clipboardHold.writeBegan()
        onReceiveClipboard(payload) { [weak self] in
            guard let self else { return }
            connection.onQueue { [weak self] in self?.clipboardWriteFinished() }
        }
    }

    private func clipboardWriteFinished() {
        clipboardHold.writeFinished()
        guard !clipboardHold.isWriting, state != .failed else { return }
        for (frame, assembled) in clipboardHold.takeHeld() {
            do {
                try handleCommand(frame, assembled: assembled)
            } catch {
                fail(error)
                return
            }
        }
    }

    /// Resuming attaches the video connection again, which asks the encoder for a keyframe.
    private func perform(_ action: ClientPictureState.Action) {
        switch action {
        case .none: break
        case .pauseVideo: onVideoEnabled?(false)
        case .resumeVideo: onVideoEnabled?(true)
        }
    }

    /// Called from the pty readers and the file work's queues as well as from this session's own.
    func sendTerminalEvent(_ event: TerminalEvent) {
        onConnectionQueue { session in
            guard session.isAuthorized else { return }
            if case .output = event, !session.outputGate.admitsTerminalOutput() { return }
            session.send(.terminalEvent, event)
        }
    }

    /// On return, the agent events kept meanwhile go out in order, and the shells are replayed from the Mac's history if their output was not sent.
    func deliverWhatWasHeld(for background: Bool) {
        guard let returned = outputGate.clientBackground(background) else { return }
        for event in returned.heldAgentEvents { send(.agentEvent, event) }
        if returned.terminalNeedsReplay {
            onTerminalRequest?(.list) { [weak self] event in self?.sendTerminalEvent(event) }
        }
    }

    /// Called from the agents' queues.
    func sendAgentEvent(_ event: AgentEvent) {
        onConnectionQueue { session in
            guard session.isAuthorized, let event = event.deliverable(readsThinking: session.capabilities.readsAgentThinking) else { return }
            if session.outputGate.holdsAgentEvent(event, cost: (try? MessageCodec.encode(event))?.count ?? 1024) { return }
            session.send(.agentEvent, event)
        }
    }

    /// Called from the preview proxy's queue.
    func sendPreviewEvent(_ event: PreviewProxyEvent) {
        onConnectionQueue { session in
            guard session.isAuthorized else { return }
            session.send(.previewEvent, event)
        }
    }

    func sendClipboard(_ payload: ClipboardPayload) {
        guard isAuthorized else { return }
        guard let encoded = try? MessageCodec.encode(payload) else { return }
        clipboardFrameID &+= 1
        for frame in ClipboardTransfer.frames(
            kind: .clipboardContent,
            payload: encoded,
            frameID: clipboardFrameID
        ) {
            connection.send(frame)
        }
    }

    /// A payload the client cut up, put back together.
    func handleChunkedPayload(_ frame: Frame) throws {
        guard let whole = try? clipboardChunks.ingest(frame) else { return }
        try handleCommand(whole, assembled: true)
    }
}

extension HostSession {
    /// The phone pings every second; a longer gap means pings stopped reaching this session, which the phone's matching line for a late reply cannot tell apart from replies lost on the way back.
    fileprivate func notePingGap() {
        let now = ContinuousClock.now
        defer { lastPingAt = now }
        guard let lastPingAt, now - lastPingAt > .milliseconds(1500) else { return }
        let gap = (now - lastPingAt) / .milliseconds(1) / 1000
        hostSessionLog.notice("a ping from the phone after \(String(format: "%.1f", gap), privacy: .public)s without one")
    }
}
