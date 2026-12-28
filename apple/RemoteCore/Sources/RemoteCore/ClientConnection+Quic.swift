import Foundation

extension ClientConnection {
    public var isQuic: Bool { quic != nil }

    func sendKeepAlive() { quic?.sendKeepAlive() }

    /// Caps the frame size the Mac can make this end buffer, or lifts the cap with nil. Set before the dial, the cap is in place for the link's first packet.
    func limitFrames(to limit: UInt32?) {
        let link = lock.withLock { () -> QuicFrameLink? in
            frameLimit = limit ?? FrameDecoder.maxFrameLength
            return _quic
        }
        link?.limitFrames(to: limit)
    }

    /// Opens the session over QUIC through the relay's UDP port, with this end's relay token in front of every packet, or over its TCP port when UDP to it is blocked.
    public func connectQuic(
        relay: RelaySession,
        identity: SelfSignedIdentity,
        pinnedServerKey: Data?,
        timeout: TimeInterval
    ) async throws {
        guard let relayAddress = QuicAddress.resolve(host: relay.videoHost, port: relay.videoPort) else {
            throw Failure.transport("The relay's address could not be resolved.")
        }
        try await connectQuic(
            to: relayAddress,
            relay: QuicEndpoint.RelayRoute(
                address: relayAddress,
                token: relay.videoToken,
                stream: QuicEndpoint.StreamRoute(host: relay.controlHost, port: relay.controlPort)
            ),
            identity: identity,
            pinnedServerKey: pinnedServerKey,
            timeout: timeout
        )
    }

    /// Opens the session over QUIC to `address`: the Mac itself on the LAN, or the relay when `relay` is given. The Mac's key is checked against `pinnedServerKey` once the handshake shows it.
    public func connectQuic(
        to address: QuicAddress,
        relay: QuicEndpoint.RelayRoute?,
        identity: SelfSignedIdentity,
        pinnedServerKey: Data?,
        timeout: TimeInterval
    ) async throws {
        let configuration = try identity.quicConfiguration()
        let handle = Task { [weak self] in
            try? await Task.sleep(for: .seconds(timeout))
            guard !Task.isCancelled else { return }
            self?.finishIfOpen(Failure.timedOut(timeout))
        }
        let frameLimit = lock.withLock { () -> UInt32 in
            timeoutTask = handle
            return self.frameLimit
        }
        do {
            let link = try QuicFrameLink.dial(address, relay: relay, configuration: configuration, label: label, handlers: QuicFrameLink.Handlers(
                onFrame: { [weak self] frame in
                    let handler = self?.lock.withLock { self?._onFrame }
                    handler?(frame)
                },
                onEstablished: { [weak self] link in self?.quicEstablished(link, pinnedServerKey: pinnedServerKey) },
                onEnded: { [weak self] ending in self?.finish(Failure(ending)) }
            ), frameLimit: frameLimit)
            // The link can end, or the wait run out, before it is stored: a finished connection keeps none.
            let (alreadyFinished, limitNow) = lock.withLock { () -> (Bool, UInt32) in
                guard closedReason == nil else { return (true, self.frameLimit) }
                _quic = link
                return (false, self.frameLimit)
            }
            if alreadyFinished { link.close(reason: "finished") }
            // Changed while the dial ran, when there was no link to tell.
            if limitNow != frameLimit { link.limitFrames(to: limitNow) }
            try await quicReady()
        } catch {
            // The wait is over whichever way it ended; left armed, the timer slept out its ten seconds holding a finished dial.
            cancelTimeout()
            throw error
        }
    }

    /// Returns once the handshake is done, or throws what ended the dial. Either may already have happened: the link was moving before this wait began.
    private func quicReady() async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            let settled = lock.withLock { () -> Result<Void, any Error>? in
                if let closedReason { return .failure(closedReason) }
                if quicIsEstablished { return .success(()) }
                readyContinuation = continuation
                return nil
            }
            if let settled { continuation.resume(with: settled) }
        }
    }

    private func quicEstablished(_ link: QuicFrameLink, pinnedServerKey: Data?) {
        cancelTimeout()
        let presented = link.peerPublicKey
        if let pinnedServerKey, !(presented.map { SPKI.matches($0, pinnedServerKey) } ?? false) {
            finish(Failure.transport("The Mac presented a different key from the one this phone paired with."))
            return
        }
        let waiting = lock.withLock { () -> CheckedContinuation<Void, any Error>? in
            guard closedReason == nil else { return nil }
            _observedServerKey = presented
            _tlsVersion = "QUIC (TLS 1.3)"
            quicIsEstablished = true
            defer { readyContinuation = nil }
            return readyContinuation
        }
        waiting?.resume()
    }
}
