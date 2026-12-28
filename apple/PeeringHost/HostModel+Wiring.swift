import AppKit
import Foundation
import PeeringKit
import RemoteCore
import os

private let hostLog = Logger(subsystem: "pl.dmq.peering.host", category: "session")

/// What ``HostModel/start()`` connects: the server's callbacks to the pipeline and the model, and the relay and terminal watching that follow once it listens.
extension HostModel {
    func loadServerIdentity(for device: DeviceIdentity, generation: Listening.Generation) -> SelfSignedIdentity? {
        let identity: SelfSignedIdentity
        do {
            // Decorative: the peer takes the real name from `ServerHello`.
            identity = try SelfSignedIdentity.loadOrCreate(role: .server, commonName: device.name)
        } catch {
            Analytics.failed(error, in: .network, context: ["operation": "load server identity"])
            let message = HostFailureText.resource(for: error)
            record("Identity unavailable: \(message)", level: .failure)
            send(.couldNotPrepare(message, of: generation))
            return nil
        }
        self.identity = identity
        record("Identity ready · key \(identity.publicKeyBytes.count) bytes")
        return identity
    }

    /// Re-pushes the catalogue when Spaces switch so the client Space picker follows; the resolver takes the new desktop picture later and pushes a second catalogue.
    func observeSpaceChanges() {
        spaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            // Nobody is there to receive it, and a phone that connects is sent a fresh one at once.
            MainActor.assumeIsolated {
                guard let self, !self.connectedClients.isEmpty else { return }
                self.coordinator?.refreshCatalog()
            }
        }
    }

    /// Built but not started: reading the catalogue needs permission, which happens on the first video connection.
    /// `generation` is the server it is made for. What it reports once that server is stopped or replaced is dropped, apart from its log lines.
    func makeCoordinator(generation: Listening.Generation) -> VideoCoordinator {
        let resolver = ScreenCaptureSourceResolver { [weak self] immediate in
            // Skipped with nobody connected: a phone that connects is sent a fresh one at once.
            Task { @MainActor [weak self] in
                guard let self, !self.connectedClients.isEmpty else { return }
                self.coordinator?.refreshCatalog(immediate: immediate)
            }
        }
        sourceResolver = resolver
        let pipeline = CapturePipeline(resolver: resolver, codec: captureCodec)
        var reports = reports(for: generation)
        addInputMapping(to: &reports)
        let coordinator = VideoCoordinator(pipeline: pipeline, reports: reports)
        // Before any capture starts, or the first stream would be built from the coordinator defaults; the setters cannot do it as this coordinator is not yet the property.
        coordinator.setCaptureFormat(resolution: streamSettings.resolution, frameRate: streamSettings.frameRate)
        return coordinator
    }

    private func reports(for generation: Listening.Generation) -> VideoCoordinator.Reports {
        var reports = VideoCoordinator.Reports()
        reports.onCatalog = { [weak self] catalog in
            Task { @MainActor [weak self] in
                guard let self, self.isCurrentServer(generation) else { return }
                self.catalog = catalog
                self.server?.broadcastCatalog(catalog)
            }
        }
        reports.onStatus = { [weak self] message in
            Task { @MainActor [weak self] in self?.record(message) }
        }
        reports.onFailure = { [weak self] error in
            Task { @MainActor [weak self] in
                guard let self else { return }
                HostTelemetry.capture(error)
                // As an event of its server, so one raised after Stop is late and is not shown as a failed status with nothing up.
                self.receive(.failed(verbatim: error.localizedDescription), from: generation)
                if self.isCurrentServer(generation) { self.announceCaptureProblem(error) }
            }
        }
        reports.onCaptureRestored = { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, self.isCurrentServer(generation) else { return }
                self.captureWasRestored()
            }
        }
        reports.onSourceChanged = { [weak self] source in
            Task { @MainActor [weak self] in
                // A stop clears the source itself, see HostModel+Listening.swift.
                guard let self, self.isCurrentServer(generation) else { return }
                self.capturingSource = source
                // Raised here, not at the ask: a source asked for before a video connection is started by the connection that follows, which would otherwise capture a window the Mac never brought to the front.
                if let source { await self.raiseSource(for: source) }
            }
        }
        return reports
    }

    private func addInputMapping(to reports: inout VideoCoordinator.Reports) {
        reports.onInputTransform = { [weak self] transform in
            // Not hopped to the main actor: `transform` may be set from any thread. nil (paused capture) keeps the last mapping.
            guard let input = self?.input else { return }
            if let transform {
                input.transform = transform
            } else if input.transform == nil {
                input.transform = DisplayGeometry.activeTransform()
            }
        }
        // The authoritative geometry for an application or window: the value above was read when capture started and a dragged window has moved since.
        reports.onGeometry = { [weak self] geometry in
            guard let transform = geometry.inputTransform else { return }
            self?.input.transform = transform
        }
    }

    /// `generation` is the listening machine's name for this server. Handing it to the callback here is the one place a server becomes its generation, so nothing later compares server objects.
    func wireVideo(of server: HostServer, to coordinator: VideoCoordinator, generation: Listening.Generation) {
        server.callbacks.onEvent = { [weak self] event in
            Task { @MainActor [weak self] in self?.receive(event, from: generation) }
        }
        // The server has already established that an authorized control session holds this client key; not repeated here.
        server.callbacks.onVideoConnection = { [weak coordinator] peer in
            coordinator?.handleVideoConnection(peer)
        }
        server.callbacks.onAudioRoute = { [weak coordinator] video, control in
            coordinator?.streamer.routeAudio(of: video, through: control)
        }
        // Straight through, off the main actor: it concerns sockets and an encoder, and must reach the pipeline with the connection it arrived on.
        server.callbacks.onVideoTransport = { [weak coordinator] clientKey, request, controlPeer in
            coordinator?.setVideoTransport(request, clientKey: clientKey, controlPeer: controlPeer)
        }
        // The relay datagram path: the answer is the sealing secret, or nil, which the session turns into silence.
        server.callbacks.onVideoKeyRequest = { [weak coordinator] clientKey, relay, announcesCandidates, controlBridge in
            coordinator?.enableVideoDatagrams(clientKey: clientKey, relay: relay, announcesCandidates: announcesCandidates, controlBridge: controlBridge)
        }
        // Nothing here ends a session: a client asking for no frames keeps its control channel, shells and the sleep assertion.
        server.callbacks.onVideoEnabled = { [weak coordinator] clientKey, enabled in
            coordinator?.setVideoEnabled(enabled, clientKey: clientKey)
        }
        server.callbacks.onClientVideoCodecs = { [weak coordinator] clientKey, codecs in
            coordinator?.setDeclaredVideoCodecs(codecs, clientKey: clientKey)
        }
    }

    func wireClipboard(of server: HostServer, generation: Listening.Generation) {
        // Asked of the pasteboard, not one type: only this end can tell a picture from text. Hops to the main thread because NSPasteboard is not safe elsewhere.
        server.callbacks.onRequestClipboard = { reply in
            DispatchQueue.main.async { reply(ClipboardPasteboard.read()) }
        }
        // The session holds later commands until `done`, so a ⌘V sent straight after the push pastes what was pushed without the network queue waiting on the main thread.
        // A push from a session of a server since stopped is dropped: nobody asked for it to replace what this Mac has copied since.
        server.callbacks.onReceiveClipboard = { [weak self] payload, done in
            DispatchQueue.main.async {
                if let self, self.isCurrentServer(generation) { ClipboardPasteboard.write(payload) }
                done()
            }
        }
    }

    /// Opens the listener; on success the relay, the terminal watcher and the hooks follow it, on failure the model says why and takes down what the start had put up.
    func startListening(_ server: HostServer, device: DeviceIdentity, identity: SelfSignedIdentity, generation: Listening.Generation) {
        do {
            try server.start()
            PostHogLog.info("remote host started", attributes: [
                "component": "host_server",
            ])
            let registration = registerWithRelay(server, device: device, identity: identity, generation: generation)
            watchTerminals(server: server, registration: registration)
            terminalHooks.attach(
                tokens: { [weak server] in server?.allPushTokens() ?? [] },
                decisionsOnly: { token in
                    PushTokenStore.shared.clientID(forToken: token).map(AgentAlertPreferences.shared.decisionsOnly(for:)) ?? false
                },
                push: { [weak registration] token, title, body, action in
                    registration?.notifyDevice(token: token, title: title, body: body, action: action)
                }
            )
            server.externalApprovalResolver = terminalHooks.resolver
        } catch {
            Analytics.failed(error, in: .network, context: ["operation": "start the listener"])
            Analytics.serverStartFailed()
            PostHogLog.error("remote host failed to start", attributes: [
                "failure_stage": "server_start",
            ])
            // Reported as a listener that died, for the same teardown: dropping only the server left the coordinator, the Space observer and the capture watch behind, and the next start added a second observer.
            receive(.listenerFailed(HostFailureText.resource(for: error)), from: generation)
        }
    }

    /// The tools belong to their server: a late word from a stopped one would hold the Mac awake with nothing left to let it go, or let go of what the next server's tools hold.
    private func agentActivityChanged(_ active: Bool, of generation: Listening.Generation) {
        guard isCurrentServer(generation) else { return }
        if active { sessionEffects.turnOn([.agentIdleSleepAssertion]) }
        sleepPrevention.agentActivityChanged(active)
    }

    private func registerWithRelay(
        _ server: HostServer, device: DeviceIdentity, identity: SelfSignedIdentity, generation: Listening.Generation
    ) -> RelayHostRegistration {
        let registration = RelayHostRegistration(
            device: device,
            identity: identity,
            onSession: { [weak server] session in server?.listenOverQuic(session) },
            onStatus: { [weak self] message in
                Task { @MainActor [weak self] in self?.record(message) }
            }
        )
        server.callbacks.onPushNeeded = { [weak registration] token, title, message in
            registration?.notifyDevice(token: token, title: title, body: message)
        }
        server.callbacks.onAgentPushNeeded = { [weak registration] token, title, message, action in
            registration?.notifyDevice(token: token, title: title, body: message, action: action)
        }
        server.callbacks.onActivityPush = { [weak registration] push, done in
            guard let registration else { return done() }
            registration.notifyActivity(push, completion: done)
        }
        registration.onActivityRefused = { [weak server] reason, requestId in
            server?.activityPushRefused(reason, requestId: requestId)
        }
        registration.onSessionEnded = { [weak server] reason in
            server?.relayEndedSession(reason: reason)
        }
        server.callbacks.onAgentActivity = { [weak self] active in
            Task { @MainActor [weak self] in self?.agentActivityChanged(active, of: generation) }
        }
        server.callbacks.onDirectPathChanged = { [weak self] in
            Task { @MainActor [weak self] in self?.noteDirectPath() }
        }
        relayRegistration = registration
        registration.start()
        return registration
    }

    private func watchTerminals(server: HostServer, registration: RelayHostRegistration) {
        let watcher = NativeTerminalWatcher()
        watcher.onAttention = { [weak server, weak registration] message, windowID in
            let tokens = server?.allPushTokens() ?? []
            // A terminal watched from outside has no session channel, so only a token handed over while a session was up can reach the phone.
            if tokens.isEmpty {
                hostLog.notice("a terminal needs the user and no device token is registered: \(message, privacy: .private)")
            }
            for token in tokens {
                registration?.notifyDevice(
                    token: token,
                    title: String(localized: "Terminal needs you"),
                    body: message,
                    source: windowID.map { CaptureSource.window($0).stableID }
                )
            }
        }
        watcher.start()
        nativeTerminalWatcher = watcher
    }
}
