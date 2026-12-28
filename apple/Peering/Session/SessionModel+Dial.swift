import Foundation
import PeeringKit
import Observation
import RemoteCore
import SwiftUI
import UIKit
import WidgetKit
import os

extension SessionModel {
    /// - Parameter old: the session this attempt supersedes, removed rather than pruned since two entries for one Mac read as "it connected twice".
    /// - Parameter intent: what the dial is for, said by whoever makes it. A flag on the model said it before, and one Mac's redial was read as another Mac's.
    /// - Returns: whether a dial was made. One the lifecycle asked for that was not is answered with its next rung.
    @discardableResult
    func connect(
        to target: ClientSession.Target,
        replacing old: MacSession?,
        timeout: TimeInterval = SessionModel.standardConnectTimeout,
        racingRelay relay: ClientSession.Target? = nil,
        intent: SessionLifecycle.DialIntent
    ) -> Bool {
        CrashLog.note("dial \(target.hostID ?? "unknown") as \(intent)\(old == nil ? "" : ", replacing a session") · \(sessions.count) open")
        guard let identity, identityFailure == nil else { return false }
        // Dialled without it, the phone would say hello under no name and the Mac would not know its own paired phone.
        guard deviceIDIsRead() else { return false }
        // Every dial passes here: tapped, resumed, from a widget or a pairing.
        guard entitlement.paywall(at: .connecting) == nil else {
            paywallReason = .trial
            return false
        }

        // A Mac already open is brought to the front, not dialled again: two sessions would be two clients on the Mac. Every route passes here.
        // Not for a ladder putting a Mac back: `old` is how it says so.
        if old == nil, let hostID = target.hostID,
           let open = sessions.first(where: { $0.hostID == hostID && $0.isLive }) {
            activateSession(open.id)
            return false
        }

        // Only the session being replaced: tearing down the active one here closed the first Mac whenever a second was opened.
        // Also a dead attempt at this same Mac, whose ladder or watch would otherwise race this dial.
        let targetHostID = target.hostID
        let superseded = old ?? sessions.first { !$0.isLive && targetHostID != nil && $0.hostID == targetHostID }
        guard let (lifecycle, announced) = dialLifecycle(for: intent, continuing: superseded) else { return false }
        let isQuiet = lifecycle.isQuietDial

        // The screen goes to the Mac from the first frame of the connecting card, so a stepped-away session dialled again does not leave the picker up behind it. Not for a quiet dial, which nobody is to see.
        if !isQuiet {
            isSessionOnScreen = true
            pausedBySteppingAway = false
        }

        // Said rather than silently refused: the ceiling is a fact about this phone, and a tap that did nothing would read as broken.
        if old == nil, openSessions.count >= Self.sessionCeiling {
            append(note: String(localized: "This device holds \(Self.sessionCeiling) Macs open at once. Close one to open another."))
            return false
        }

        let record = DialRecord(for: target)
        if !isQuiet {
            // Remembered for the widget, which can offer to connect but cannot know to what. Written twice: the app reads its own defaults, the widget only the shared container.
            LastMacStore().recordDial(name: target.displayName, lastMacID: record.lastMacID)
            SharedStore.lastHostName = target.displayName
            // A widget is not told anything, so without this it keeps showing the previous Mac until the system refreshes it.
            WidgetCenter.shared.reloadAllTimelines()
            // Not the moment to ask for notifications, which is ``SessionNotifier/somethingToTell()``: only what is already allowed is registered, and the notifier learns how to see this dial's cover.
            notifier.prepareForFirstConnect(isCoverUp: { [weak self] in self?.isUnderConnectionCover ?? false })
            // Read by the failure card on the picker, which a quiet dial leaves as it was.
            remotePairingHostID = record.pairingHostID
        }

        let session = MacSession(model: self, renderer: renderer)

        // Every field from the record, none left from an earlier session: a punched path belongs to the session that proved it.
        session.connectionPath = record.connectionPath
        session.movedPath = record.movedPath
        if let host = record.lanHostToRemember { rememberLANHost(host) }
        if old == nil { Analytics.connectStarted(route: .init(target), sessionRef: session.telemetry.sessionRef) }
        // Fresh for the path this session just chose: the policy's tier is tuned per path.
        session.autoQualityPolicy = AutoQualityPolicy(path: session.autoQualityPath, ceiling: session.videoCeiling)
        session.lastAutoDroppedFrames = 0

        session.lifecycle = lifecycle
        if let old, let targetID = target.hostID, targetID == old.hostID { session.carry(from: old, intent: intent) }

        // After the carry above, which replaces the telemetry: begun earlier, a resumed dial's route was overwritten and `route_attempts` showed the previous session's.
        session.beginRoute(.init(session.connectionPath))

        session.hostName = target.displayName
        // Before the hello: without the ID, `shownName` cannot find the user's rename and the reconnecting card shows the Mac's own name.
        if let targetID = target.hostID { session.hostID = targetID }
        session.hostPlatform = HostPlatformMemory().platform(forHostID: target.hostID)

        let race = relay == nil ? nil : DialRace(session: session)
        session.dialRace = race
        let (wire, gate) = makeWire(for: session, identity: identity, race: race)
        let resumeSource = (old?.hostID == target.hostID ? old?.sourceToResume : nil) ?? rememberedDisplay(hostID: target.hostID)
        wire.resumeSource = resumeSource
        let takesOver = intent == .takeOver
        wire.takesOver = takesOver
        if let hostID = target.hostID, allowsRelay, pins.hostIDs.contains(hostID) {
            wire.relayAccess = RelayAccess(hostID: hostID, entitlement: relayEntitlement)
        }
        session.wire = wire
        // Retires what it replaces before the new wire dials: left to run, the first connection drops mid-handshake at the peer, which with a retry is a loop.
        place(session, replacing: old)
        publishOpenMacs()
        // The rest of what announcing the dial asked for was the replaced session's, which is retired.
        for case .tellActivity(let card) in announced { session.tellActivity(card) }

        // Whether a missing picture could be a network blocking video depends on where the Mac is: Bonjour means this network, while the relay and a typed address cross networks nobody here controls.
        // On the relay the picture shares the control channel, so asking there reduces rate rather than moving.
        wire.videoFallbackEnabled = session.connectionPath != .lan
        session.startVideoPolling()

        let connectTask = Task { [weak session, weak wire] in
            guard let wire else { return }
            await wire.connect(to: target, timeout: timeout)
            await MainActor.run {
                guard session?.wire === wire else { return }
                session?.connectTask = nil
            }
        }
        session.connectTask = connectTask

        if let race, let relay {
            race.add(wire, gate: gate, path: session.connectionPath ?? .lan)
            race.startLater(after: Self.relayHeadStart) { [weak self, weak session] in
                guard let self, let session, session.dialRace === race else { return }
                let (rival, rivalGate) = self.makeWire(for: session, identity: identity, race: race)
                race.add(rival, gate: rivalGate, path: .relay)
                session.beginRoute(.relay)
                rival.resumeSource = resumeSource
                rival.takesOver = takesOver
                rival.videoFallbackEnabled = true
                Task { await rival.connect(to: relay, timeout: Self.standardConnectTimeout) }
            }
        }
        return true
    }

    /// The lifecycle the dial carries and what announcing it asked for, or nil when the lifecycle refuses the dial: a handover of a session that is neither up nor dialling.
    /// Taken from the session the dial replaces, since it is one per Mac and each dial still builds a new object. A dial the lifecycle asked for is already under way in it.
    private func dialLifecycle(
        for intent: SessionLifecycle.DialIntent, continuing superseded: MacSession?
    ) -> (SessionLifecycle, [SessionLifecycle.Effect])? {
        var lifecycle = superseded?.lifecycle
            ?? SessionLifecycle(isAppInBackground: UIApplication.shared.applicationState == .background)
        let event: SessionLifecycle.Event
        switch intent {
        case .resume, .returnFromBackground: return lifecycle.currentDial?.intent == intent ? (lifecycle, []) : nil
        case .open: event = .opened(takingOver: false)
        case .takeOver: event = .opened(takingOver: true)
        case .restore: event = .restoredAtLaunch
        case .handover: event = .handedOver
        }
        let effects = lifecycle.handle(event, at: .now)
        guard lifecycle.currentDial?.intent == intent else { return nil }
        return (lifecycle, effects)
    }

    /// The LAN is free so it gets the first chance, but a Mac on the same network answers well within this.
    static let relayHeadStart: Duration = .milliseconds(300)

    private func makeWire(
        for session: MacSession,
        identity: SelfSignedIdentity,
        race: DialRace?
    ) -> (ClientSession, WireGate) {
        // Bound outside the closure (network queue). Frames and configs go straight to the renderer's queue in wire order: hopping the main actor would put a 60 Hz stream behind layout.
        let renderer = self.renderer
        // Each wire is one dial's, so what it reports is told from a replaced wire's by the number.
        let dial = session.lifecycle.dialNumber
        let gate = WireGate(admitted: race == nil)
        // The sound's frames take the same way round the main actor; the player they find is the one this dial's description built.
        let sound = session.sound
        let wire = ClientSession(
            identity: identity,
            clientID: device.id,
            clientName: device.name,
            pins: pins,
            onEvent: { event in
                switch event {
                case .video(.frame(let frame)):
                    if gate.pass(video: .frame(frame)) { renderer.enqueue(frame) }
                case .video(.config(let config)):
                    if gate.pass(video: .config(config)) { renderer.configure(config) }
                case .audio(.frame(let frame)):
                    if gate.isAdmitted { sound.value(forDial: dial)?.enqueue(frame) }
                default:
                    break
                }
            }
        )
        follow(wire, into: session, ofDial: dial, gate: gate, race: race)
        wire.sessionRef = session.telemetry.sessionRef
        return (wire, gate)
    }

    /// The one reader of a wire's events, so the session is given them in the order the wire reported them. It ends with the wire, whose events end when it is disconnected or released.
    private func follow(_ wire: ClientSession, into session: MacSession, ofDial dial: Int, gate: WireGate, race: DialRace?) {
        let events = wire.events
        Task { @MainActor [weak wire, weak session, weak race] in
            for await event in events {
                // Asked on the actor a race is decided on, so nothing is filed with a race after its wire has won.
                if gate.isAdmitted {
                    session?.apply(event, ofDial: dial)
                } else if let wire {
                    race?.receive(event, from: wire)
                }
            }
        }
    }
}

extension MacSession {
    /// What belongs to the Mac and not to one attempt at it, brought onto the object a dial of that Mac builds. Where the session is in its life is not among it: that is the lifecycle, moved whole.
    fileprivate func carry(from old: MacSession, intent: SessionLifecycle.DialIntent) {
        // The way the Mac was being used survives a blip; the screen re-applies it, including the paused picture, when the new object is ready.
        mode = old.mode
        modeResolved = old.modeResolved
        // And which source was on screen: the Mac keeps capturing the same display across a client reconnect, so forgetting it would make `PictureIdentity` read a different picture and `RemoteScreen` reset zoom and pan.
        activeSourceID = old.activeSourceID
        // The arrangement choices, not `isAskingForMosaic` or `askedMosaicLayout`: those are side effects of asking, and the reconnect's catalogue-triggered re-ask (`pendingSourceReassertion`) writes them from these. Uncarried, `activeSourceID` named the arrangement while nothing else agreed: no borders, no tile taps, no way back.
        mosaicChoices = old.mosaicChoices
        // The renderer and screen survive a reconnect, so the description of the picture they show must too, or the grid looks intact but has no overlay or hit targets until a matching config arrives. The next source-tagged config replaces it.
        pictureMosaicLayout = old.pictureMosaicLayout

        // Only a dial the app made: a connection the person opens starts the tallies, the route list and the Apps tray again.
        guard !intent.isByPerson else { return }
        // A dial the lifecycle asked for had its telemetry carried as it was asked. See ``MacSession/perform(_:since:)``.
        telemetry = intent.isAskedForByLifecycle ? old.telemetry : old.telemetry.carriedToRetry(afterGivingUp: false)
        // A blip must not empty the Apps tray. The Mac resends the catalogue on `.ready` and `apply(catalog:)` replaces it.
        catalog = old.catalog
        // A quiet dial is made behind what the person was last shown, which stays up until the dial has something for them.
        if lifecycle.isQuietDial {
            phase = old.phase
            failureCause = old.failureCause
        }
    }
}

extension Analytics.Route {
    fileprivate init(_ target: ClientSession.Target) {
        switch target {
        case .discovered: self = .discovered
        case .relay: self = .relay
        case .relayPairing: self = .pairing
        case .address: self = .address
        case .tailnet: self = .tailnet
        }
    }
}
