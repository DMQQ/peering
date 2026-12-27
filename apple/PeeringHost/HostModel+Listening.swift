import AppKit
import Foundation
import PeeringKit
import RemoteCore
import os

private let hostLog = Logger(subsystem: "pl.dmq.peering.host", category: "session")

/// Where the listening machine's effects are carried out. `server` is set and cleared only here, and only because the machine asked.
extension HostModel {
    /// From a server's callback, under the generation that server was wired with.
    func receive(_ event: HostEvent, from generation: Listening.Generation) {
        send(.server(event.listeningEvent, of: generation, outlivesItsServer: event.outlivesItsServer), about: event)
    }

    /// Whether something a session or a coordinator of this server asked for may still be carried out. See ``HostListening/isCurrent(_:)``.
    func isCurrentServer(_ generation: Listening.Generation) -> Bool {
        listening.isCurrent(generation)
    }

    func perform(_ effect: Listening.Effect, about event: HostEvent?) {
        switch effect {
        case .startServer(let generation):
            startServer(generation)
        case .apply:
            if let event { apply(event) }
        case .ignoreLate:
            hostLog.debug("ignored a late event from a server no longer running")
        case .lastClientLeft:
            lastClientLeft()
        case .endSessionEffects:
            // Shut before the release in the undo: a key the stopped server's sessions press after it has nothing left to let it go.
            offDesktopGate?.stop()
            undoSessionEffects(for: .hostStopped)
        case .forgetClients:
            forgetConnectedClients()
        case .stopServer:
            stopServer()
        }
    }

    /// No display is made here: starting the host is not a phone asking for one, see VirtualDisplayManager.
    private func startServer(_ generation: Listening.Generation) {
        // Before anything opens a session of its own: whatever is in the store at this moment was
        // left by the last process. See ``adoptAbandonedSessions()``.
        adoptAbandonedSessions()
        sleepPrevention.hostStarted()
        let device = DeviceIdentity.loadOrCreate(defaultName: Self.defaultDeviceName)
        deviceName = device.name
        deviceID = device.id

        let pins = PinStore(service: "pl.dmq.peering.pins")
        self.pins = pins
        pairedClientIDs = pins.peerIDs

        guard let identity = loadServerIdentity(for: device, generation: generation) else { return }

        // Until something is captured, map the pointer against the display the user is looking at.
        input.transform = DisplayGeometry.activeTransform()
        observeSpaceChanges()
        startCaptureEnvironmentWatch()

        let coordinator = makeCoordinator(generation: generation)
        self.coordinator = coordinator
        let server = HostServer(identity: identity, device: device, pins: pins, port: port)
        wireVideo(of: server, to: coordinator, generation: generation)
        wireInput(of: server, to: coordinator, generation: generation)
        wireClipboard(of: server, generation: generation)
        wireHostSettings(of: server, generation: generation)
        self.server = server
        // The server's own, on from here to the quit: a stop takes them down inside the server.
        sessionEffects.turnOn([.routineScheduler, .agentProcesses, .terminalShells, .connections])
        startListening(server, device: device, identity: identity, generation: generation)
    }

    /// The server and what ``startServer(_:)`` put up with it. Safe with nothing up, which is how a stop asked while idle runs.
    private func stopServer() {
        sleepPrevention.hostStopped()
        // The chats' tools die with the server without saying they went idle, and what it says from here on is not heard.
        sleepPrevention.agentActivityChanged(false)
        let registration = relayRegistration
        if let server {
            // The relay link outlives the listener until the cards' end events have left through it.
            server.stop(afterLiveActivitiesEnd: { registration?.stop() })
        } else {
            registration?.stop()
        }
        server = nil
        relayRegistration = nil
        nativeTerminalWatcher?.stop()
        nativeTerminalWatcher = nil
        terminalHooks.detach()
        coordinator?.stop()
        coordinator = nil
        // Said here: the stopped coordinator's own word that nothing is captured arrives once its server is no longer the current one, and is not heard.
        capturingSource = nil
        offDesktopGate = nil
        if let observer = spaceObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
            spaceObserver = nil
        }
        stopCaptureEnvironmentWatch()
        giveBackStreamPreferencesForStop()
        send(.tornDown)
    }

    /// The server stays up, so the keep-awake switches get a say that a stop does not give them.
    private func lastClientLeft() {
        undoSessionEffects(for: .lastClientLeft)
        sleepPrevention.lastClientLeft()
    }

    /// Stop's half of a disconnect: the cancelled sessions may not report one, and one reported late is no longer heard.
    private func forgetConnectedClients() {
        let leaving = connectedClients
        connectedClients = []
        for client in leaving { record("\(client.name) disconnected") }
        // A session can be open for a client already off the list (one just unpaired), and nothing later would close it.
        for id in Set(leaving.map(\.id)).union(sessionHistory.openSessionIDs) { endSession(id: id) }
    }
}

private extension HostEvent {
    /// What the listening machine keeps state for; the rest it only decides whether to hear.
    var listeningEvent: HostModel.Listening.ServerEvent {
        switch self {
        case .listening(let port): .listenerReady(port: port)
        case .listenerFailed(let message): .listenerFailed(message)
        case .failed(let message): .problem(message)
        case .clientConnected(let clientID, _, _, _, _): .clientConnected(clientID)
        case .clientDisconnected(let clientID, _): .clientDisconnected(clientID)
        case .stopped, .pairingCode, .pairingNeedsApproval, .pairingCompleted, .pairingAbandoned: .other
        }
    }
}
