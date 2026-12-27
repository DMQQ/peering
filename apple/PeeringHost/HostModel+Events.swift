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
    // MARK: - Event handling

    /// What an event says about itself, once the listening machine has heard it. The status, the server and what the last client's going undoes are the machine's and are not touched here. See HostModel+Listening.swift.
    func apply(_ event: HostEvent) {
        switch event {
        case .listening(let port):
            record("Listening on port \(port) as “\(deviceName)”")

        case .stopped:
            record("Stopped listening")

        case .listenerFailed(let message):
            record(message, level: .failure)

        case .clientConnected(let clientID, let clientName, let viaRelay, let acceptsFileOffers, let detail):
            if !isConnected(clientID) {
                connectedClients.append(
                    ConnectedClient(id: clientID, name: clientName, since: Date(), viaRelay: viaRelay, acceptsFileOffers: acceptsFileOffers)
                )
            }
            // Recorded first so the name outlives the connection; assigned because a client may rename itself.
            if clientNames[clientID] != clientName {
                clientNames[clientID] = clientName
                UserDefaults.standard.set(clientNames, forKey: Self.clientNamesKey)
            }
            // Before the source the phone names in its hello is looked up: a window moved or
            // resized while nobody was connected would otherwise be captured where it used to be.
            coordinator?.forgetWindowListIfStale()
            beginSession(id: clientID, name: clientName)
            // What a connected phone has on, or can turn on where the main actor does not see it: a held key, the thumbnails watch.
            sessionEffects.turnOn([.screenWatch, .inputWatchers, .sourceThumbnails, .heldInput, .displaySleepAssertion])
            startScreenWatch()
            let input = self.input
            let coordinator = self.coordinator
            textFocusWatcher.start(
                transform: { input.transform },
                viewedProcess: { [weak coordinator] in
                    ViewedProcess.owning(coordinator?.liveSource, ownerOfWindow: WindowOwner.processID(ofWindow:))
                },
                // The lock screen's password field is not one to open the phone's keyboard for: the lock notice comes up to a poll later, and the phone's unlock sheet handles it.
                onChange: { [weak server] focus in
                    server?.broadcastTextFocus(HostModel.isScreenLocked ? TextFocus(isEditable: false) : focus)
                },
                onField: { [weak server] state in server?.broadcastFieldState(state) }
            )
            frontmostAppWatcher.start { [weak server] app in server?.broadcastFrontmostApp(app) }
            pointerWatcher.start(
                transform: { input.transform },
                lastInjected: { input.clickLocation },
                onMove: { [weak server] point in server?.broadcastPointer(point) }
            )
            input.lock.withLock {
                input.onJoystickSettled = { [weak server] location in
                    guard let transform = input.transform else { return }
                    server?.broadcastPointer(transform.normalizedPoint(fromGlobal: location))
                }
            }
            record("\(clientName) connected · \(detail)")
            // Now, not on the push interval: the client waits for it to ask for its last source. A Screen Recording refusal here is left for the video path to report.
            coordinator?.refreshCatalog(immediate: true)
            sleepPrevention.clientConnected()

        case .clientDisconnected(let clientID, let clientName):
            connectedClients.removeAll { $0.id == clientID }
            endSession(id: clientID)
            record("\(clientName) disconnected")

        case .pairingCode(let sessionID, let code, let secret, let clientName, let isRemote):
            pairing = PairingPrompt(sessionID: sessionID, clientName: clientName, code: code, secret: secret, isRemote: isRemote)
            record(isRemote
                   ? "Pairing request from \(clientName), over the relay"
                   : "Pairing request from \(clientName)")
            // The code is not logged: the unified log is readable by any local process, and the
            // digits are already on screen for the user to compare.
            hostLog.notice("pairing code displayed for \(clientName, privacy: .public)")

        case .pairingNeedsApproval(let sessionID, _):
            if pairing?.sessionID == sessionID { pairing?.needsApproval = true }

        case .pairingAbandoned(let sessionID):
            // A phone that quits or is relaunched mid-pairing leaves a question nobody is asking: its buttons would answer a session that no longer exists.
            if pairing?.sessionID == sessionID { pairing = nil }

        case .pairingCompleted(let sessionID, let clientName, let accepted):
            if pairing?.sessionID == sessionID { pairing = nil }
            showPairingOutcome(PairingOutcome(clientName: clientName, accepted: accepted))
            pairedClientIDs = pins?.peerIDs ?? []
            record(accepted ? "Paired with \(clientName)" : "Pairing with \(clientName) rejected")

        case .failed(let message):
            record(message)
        }
    }

    /// The fallback route moves the Space without the Dock show/hide cycle, so the display can keep compositing the old desktop (a tile showing two desktops, or a frozen picture) until something moves.
    /// AXIsProcessTrusted and the symbol both say the chord route is available; only a chord that moves nothing reveals unbound Move left/right a space shortcuts (symbolichotkeys entries 79 and 80).
    func report(spaceSwitchRoute route: SpaceSwitchRoute, index: Int, display: UInt32) {
        switch route {
        case .chord:
            record("Desktop \(index) on display \(display) accepted")
        case .direct(.chordDidNotLand), .direct(.shortcutsUnbound):
            record(
                """
                Desktop \(index) switched, but the picture may still show the one before it. This \
                Mac's "Move left a space" and "Move right a space" shortcuts have no keys set, so \
                the switch has no transition to follow. Turn them on in System Settings > Keyboard \
                > Keyboard Shortcuts > Mission Control.
                """,
                level: .warning
            )
        case .direct(.pointerElsewhere):
            record(
                "Desktop \(index) switched. Move the pointer onto this display first for the picture to follow it.",
                level: .warning
            )
        case .direct(.noPermission):
            record(
                "Desktop \(index) switched. Grant Peering the Accessibility permission for the picture to follow it.",
                level: .warning
            )
        case .direct(.noApproach):
            record("Desktop \(index) on display \(display) accepted")
        case .refused:
            record(
                "Desktop \(index) on display \(display) refused by the window server",
                level: .warning
            )
        }
    }

    func record(_ message: LocalizedStringResource, level: HostLogEntry.Level = .info) {
        append(HostLogEntry(level: level, message: message))
    }

    /// For text that is already a finished sentence, such as a system error.
    func record(verbatim message: String, level: HostLogEntry.Level = .info) {
        append(HostLogEntry(level: level, verbatim: message))
    }

    private func append(_ entry: HostLogEntry) {
        // `.public`: the one sensitive value, the pairing code, is never logged. Always English.
        hostLog.notice("\(entry.message, privacy: .public)")
        log.append(entry)
        if log.count > Self.maxEvents {
            log.removeFirst(log.count - Self.maxEvents)
        }
    }
}
