import PeeringKit
import RemoteCore
import SwiftUI

/// An event belongs to the connection that delivered it, so it is applied to that connection's state: an event from one Mac must not move another's picture, phase or terminals. Every mutation is `self.`; only app-wide consequences (notification, Live Activity, history store, reconnect ladder) reach through ``model``.
extension MacSession {
    /// - Parameter dial: the number of the dial whose wire reports. One that has been replaced still speaks for a moment, and nothing it says is about the session now.
    func apply(_ event: ClientSession.Event, ofDial dial: Int) {
        guard dial == lifecycle.dialNumber else { return }
        switch event {
        case .phase(let phase):
            apply(phase: phase, ofDial: dial)
        case .host(let hello):
            apply(hello: hello)
        case .catalog(let catalog):
            apply(catalog: catalog)
        case .video(let event):
            apply(video: event)
        case .latency(let milliseconds):
            latencyMilliseconds = milliseconds
            lastControlAnswerAt = .now
            logLatencyIfDue(milliseconds)
            updateLatencyIsPoor()
            if let perceived = perceivedLatencyMilliseconds { warnIfConnectionIsVeryBad(perceived) }
        case .linkStalled(let stalled):
            linkIsStalled = stalled
            if stalled { logEvent("The link went quiet, holding input until the Mac answers") }
        case .pathLatency(let milliseconds, let fromPeer):
            pathLatencyMilliseconds = milliseconds
            pathLatencyIsDirect = fromPeer
            updateLatencyIsPoor()
            if let perceived = perceivedLatencyMilliseconds { warnIfConnectionIsVeryBad(perceived) }
        case .datagramCounts(let counts):
            datagramCounts = counts
        case .datagramLoss(let fraction):
            datagramLoss = fraction
            adaptParity(toLoss: fraction)
        case .note(let message):
            append(note: message)
        case .path(let path):
            // Recorded and deliberately not shown: the session already logs a note when it changes. Not folded into ``connectionPath``: the relay meters by splice time whether or not video went around it, so moving the path off `.relay` would make ``SessionModel/relayLiveSegments`` leave out sessions the relay still charges for.
            movedPath = path
            // A session that began on the LAN and was carried onto the relay is a relayed session from here, for the chip and for the relay time it spends.
            if path == .relay, connectionPath == .lan { connectionPath = .relay }
            model.publishOpenMacs()
        case .handover(let report):
            logEvent("Moved onto the relay: \(report.outcome.rawValue) after \(report.milliseconds) ms (\(report.trigger.rawValue))")
            Analytics.networkHandover(report, interface: model.networkContext.interface, sessionRef: telemetry.sessionRef)
        case .directProbeRefused(let spareIDs):
            Analytics.directProbeRefused(spareIDs: spareIDs, interface: model.networkContext.interface, sessionRef: telemetry.sessionRef)
        case .directPath(let outcome):
            // The other half: `path` says where the picture is arriving when it works; this says what the attempt came to when it does not. Shown rather than logged because a failure has no note in the session log to find it in.
            directPathStatus = outcome
            append(note: String(localized: "Direct path: \(outcome.summary)"))
            if outcome.isResolved, !recordedDirectPathResult {
                recordedDirectPathResult = true
                Analytics.directPathResolved(
                    outcome: outcome,
                    interface: model.networkContext.interface,
                    path: connectionPath?.rawValue ?? "unknown",
                    sessionRef: telemetry.sessionRef
                )
            }
        case .remoteNotice(let message):
            remoteNotice = message
            reportLockToWidget()
            logEvent(message?.message.map { "Mac notice: \($0)" } ?? "Mac notice cleared", toSystemLog: false)
            // A locked Mac draws no frames for an application or window, so a session resumed on one would sit paused with no password in reach. Go to the lock screen as Unlock would; the detour restores the source once unlocked.
            if let displayID = message?.lockedDisplayID, isActive, unlockDetour == nil,
               model.activeSourceID != CaptureSource.display(displayID).stableID {
                model.showLockScreen(on: displayID)
            }
            // Unlocked: go back to what Unlock left, unless the user has moved on since.
            if message?.lockedDisplayID == nil, let detour = unlockDetour {
                unlockDetour = nil
                if isActive, activeSourceID == detour.lockScreen.stableID {
                    model.selectSource(detour.returnTo)
                    model.showKeyboard = false
                }
            }
        case .textFocus(let focus):
            macFocus.textFieldFocused = focus.isEditable
            if isActive { model.textFocusChanged(focus) }
        case .hostSettings(let settings):
            hostSettings = settings
        case .wallpaper(let jpeg):
            if let hostID { WallpaperStore.save(jpeg, hostID: hostID) }
        case .fileOffer(let offer):
            // Fetched through the session on screen, so an offer from another is not one it could fetch.
            if isActive { model.receiveFile(offer) }
        case .frontmostApp(let app):
            macFocus.frontmostApp = app
        case .pointer(let point):
            if isActive { model.hostPointer = HostPointer(point: point, serial: model.hostPointer.serial + 1) }
        case .fieldState(let state):
            if isActive { model.fieldStateChanged(state) }
        case .clipboard(let payload):
            hostClipboard = payload
            clipboardPulling = false
            // Text pulls are filed; pictures are not, deliberately: the history lives in `UserDefaults` and is read at launch, so twelve screenshots would be a hundred megabytes of PNG in a plist. A picture history needs a file store with its own eviction.
            if let text = payload.text { model.rememberClipboard(text) }
        case .audio(let event):
            switch event {
            case .config(let config):
                // Held for this dial, which is where its wire's frames find it; see ``audioPlayer``.
                sound.hold(RemoteAudioPlayer(config: config), ofDial: dial)
                logEvent("Sound from the Mac: \(Int(config.sampleRate)) Hz, \(config.channelCount) channels, \(audioPlayer == nil ? "player could not start" : (shouldPlayAudio ? "playing" : "muted here"))")
                // A fresh player per stream, so the preference, plan and whether this is the Mac on screen are handed to each. See ``shouldPlayAudio``: a free user's audio and a background Mac's audio are still sent, and this stops them playing.
                refreshAudioMuteState()
            case .frame:
                break // Handled on the network queue; see `makeWire`.
            }
        case .terminal(let event):
            apply(terminal: event)
        case .agent(let event):
            apply(agent: event)
        case .hostStopped:
            // Arrives just before the failure it explains, so that failure ends the session instead of arming the ladder against a Mac that is no longer listening.
            handle(.macAskedToStop)
        case .relayRemaining(let seconds):
            model.relayRemainingSecondsFromRelay = RelayRemainingReport(
                seconds: TimeInterval(seconds),
                receivedAt: Date()
            )
        case .relayQuotaExceeded:
            applyRelayQuotaExceeded()
        case .hostAddresses(let addresses):
            if let hostID { RememberedMacAddresses.record(announced: addresses, for: hostID) }
        }
    }
}

extension MacSession {
    /// A session that can hear the Mac knows whether it is locked; the widget keeps the answer after the session ends.
    func reportLockToWidget() {
        guard let hostID else { return }
        model.report([hostID: MacUnlockGate.isLocked(remoteNotice) ? .locked : .online], from: .session)
    }
}

extension MacSession {
    /// The one answer to where this session is; nil before it has a route.
    var sessionPath: SessionPath? { connectionPath.map { SessionPath(dialled: $0, moved: movedPath) } }
}
