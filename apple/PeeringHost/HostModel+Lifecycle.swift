import AppKit
import ApplicationServices
import Foundation
import IOKit.pwr_mgt
import Observation
import PeeringKit
import RemoteCore
import WidgetKit
import os

private let hostLog = Logger(subsystem: "pl.dmq.peering.host", category: "session")

extension HostModel {
    // MARK: - Lifecycle

    func start() {
        // No useful partial host: without Screen Recording there is no picture, without Accessibility input is discarded.
        send(.startAsked(permitted: permissions.allRequiredGranted))
    }

    /// Takes a held modifier, privacy, sleep prevention and every requested display with it: a monitor left behind is not repairable from this window.
    func stop() {
        send(.stopAsked)
    }

    /// The gate first: input it still held for a desktop switch would otherwise be pressed after the release.
    func releaseInputLeftHeld() {
        input.queue.sync {
            offDesktopGate?.clientsLeft()
            input.releaseAll()
        }
    }

    /// For a Stop and a quit. Shut before the release: the server's sessions go on sending, at a quit until the process is gone, and a key pressed after the release stayed down with nothing left to let it go.
    func endInput() {
        input.queue.sync {
            offDesktopGate?.stop()
            input.releaseAll()
        }
    }

    /// The stream is rebuilt while the video connection is kept, so the client sees a new config and keyframe. The source is looked up at switch time, so a vanished one fails here and the failure names it.
    func applyCaptureSource(_ source: CaptureSource) {
        // The first source of a session is the starting point, not a change.
        if let previous = lastCountedCaptureSource, previous != source {
            Analytics.track(.captureSourceChanged)
        }
        lastCountedCaptureSource = source
        sessionEffects.turnOn([.captureSourceCount])
        guard let coordinator else {
            // Nothing captures yet; a client that opens a video connection later gets the default source.
            record("Capture source requested before any video connection")
            return
        }

        Task { [weak self] in
            do {
                try await coordinator.switchSource(source)
            } catch {
                Analytics.failed(error, in: .capture)
                let message = HostFailureText.resource(for: error)
                self?.record("Could not switch capture source: \(message)", level: .failure)
                // And the Mac stops offering it: a window that closed or one ScreenCaptureKit lists but will not render would otherwise stay in the picker as a dead row. Windows and applications only. See CaptureSourceResolver/markUncapturable(_:).
                if let capture = error as? CaptureError, case .sourceUnavailable = capture {
                    switch source {
                    case .window, .application: self?.coordinator?.markUncapturable(source)
                    case .display, .mosaic: break
                    }
                }
            }
        }
    }

    func unpairAll() {
        Analytics.track(.unpairedAll)
        guard let pins else { return }
        if server?.unpairAll() ?? pins.removeAll() {
            pairedClientIDs = []
            if server == nil { deleteStoredWork(ownedBy: nil) }
            forgetWhatWasKeptPerPhone()
            record("All paired clients removed")
        } else {
            record("Could not clear paired clients", level: .failure)
        }
    }

    /// What goes whenever every pin goes, by Forget all or by a reset of pins that could not be read.
    func forgetWhatWasKeptPerPhone() {
        // Names go with the pins, or the device list would name phones it will never let back in.
        clientNames = [:]
        HostDefaults.standard.clientNames.remove()
        // And the tokens: a token lets this Mac reach a phone with no session, so an unpaired device would keep being told about terminals. See PushTokenStore.
        PushTokenStore.shared.forgetAll()
        AgentAlertPreferences.shared.forgetAll()
        relayRegistration?.dropAllPending()
    }

    func resolvePairing(approved: Bool) {
        guard let sessionID = pairing?.sessionID else { return }
        server?.resolvePairingApproval(sessionID: sessionID, approved: approved)
    }

    /// Drops a connection but leaves the phone trusted: the pin stays, so it reconnects without a pairing code.
    func disconnect(clientID: String) {
        Analytics.track(.clientDisconnected)
        server?.disconnect(clientID: clientID)
        record("Disconnected \(displayName(for: clientID))")
    }

    func unpair(clientID: String) {
        Analytics.track(.unpaired)
        guard let pins else { return }
        let removed = server?.unpair(clientID: clientID) ?? pins.remove(peerID: clientID)
        guard removed else {
            record("Could not remove \(displayName(for: clientID))", level: .failure)
            return
        }

        if server == nil { deleteStoredWork(ownedBy: clientID) }
        let name = displayName(for: clientID)
        pairedClientIDs.removeAll { $0 == clientID }
        connectedClients.removeAll { $0.id == clientID }
        clientNames.removeValue(forKey: clientID)
        HostDefaults.standard.clientNames.set(clientNames)
        // The token goes with the pin, or a phone no longer trusted could still be reached with no session up.
        if let token = PushTokenStore.shared.token(for: clientID) { relayRegistration?.dropPending(token: token) }
        PushTokenStore.shared.forget(clientID: clientID)
        AgentAlertPreferences.shared.forget(clientID: clientID)
        record("Forgot \(name)")
    }

    /// With hosting stopped nothing runs, and what a phone left is only on disk. See ``HostServer/deleteWork(ownedBy:)``.
    private func deleteStoredWork(ownedBy clientID: String?) {
        AgentSessionManager.defaultStore().removeAll(ownedBy: clientID)
        let routines = AgentRoutineStore.standard()
        do {
            let kept = try routines.load().filter { clientID != nil && $0.ownerClientID != clientID }
            try routines.save(kept)
        } catch {
            hostLog.error("an unpaired phone's routines could not be deleted: \(String(describing: error), privacy: .public)")
        }
    }

    func refreshPermissions() {
        permissions.refresh()
    }
}
