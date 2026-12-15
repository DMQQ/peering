import CoreGraphics
import Foundation
import IOKit.pwr_mgt
import PeeringKit
import RemoteCore
import os

private let hostLog = Logger(subsystem: "pl.dmq.peering.host", category: "session")

// MARK: - Sessions

extension HostModel {
    /// Persisted as it goes: a session whose end never arrives (quit, crash, rebuild) is the one worth looking up.
    struct OpenSession: Codable {
        var deviceName: String
        var started: Date
        /// Cumulative and never reset, so the session cost is a later read minus this.
        var bytesAtStart: Int
        /// Becomes the end time if no end ever arrives.
        var lastSeen: Date
        var bytes: Int
    }

    static let sessionsKey = "Peering.sessions"
    static let openSessionsKey = "Peering.openSessions"
    static let maxSessions = 20

    func saveOpenSessions() {
        guard let data = try? JSONEncoder().encode(openSessions) else { return }
        UserDefaults.standard.set(data, forKey: Self.openSessionsKey)
    }

    func adoptAbandonedSessions() {
        guard !hasAdoptedAbandonedSessions else { return }
        hasAdoptedAbandonedSessions = true
        guard !openSessions.isEmpty else { return }
        // Oldest first, so the list still reads newest-first after each is inserted at the top.
        for open in openSessions.values.sorted(by: { $0.started < $1.started }) {
            record(
                "\(open.deviceName) was still connected when the host last stopped",
                level: .warning
            )
            sessions.insert(
                HostSessionRecord(
                    deviceName: open.deviceName,
                    started: open.started,
                    ended: open.lastSeen,
                    bytes: open.bytes
                ),
                at: 0
            )
        }
        if sessions.count > Self.maxSessions {
            sessions.removeLast(sessions.count - Self.maxSessions)
        }
        openSessions = [:]
        saveOpenSessions()
        saveSessions()
    }

    func saveSessions() {
        if sessions.count > Self.maxSessions {
            sessions.removeLast(sessions.count - Self.maxSessions)
        }
        if let data = try? JSONEncoder().encode(sessions) {
            UserDefaults.standard.set(data, forKey: Self.sessionsKey)
        }
    }

    func beginSession(id: String, name: String) {
        openSessions[id] = OpenSession(
            deviceName: name,
            started: Date(),
            bytesAtStart: coordinator?.streamStatistics.bytesSent ?? 0,
            lastSeen: Date(),
            bytes: 0
        )
        HostTelemetry.sessionStarted(clientID: id, droppedFrames: coordinator?.streamStatistics.dropped ?? 0)
        saveOpenSessions()
        hostLog.notice("session opened for \(id, privacy: .public)")
    }

    /// The screen watch ticks once a second, so an abandoned session's end time is at most this many seconds stale. UserDefaults writes cost more than a minute's staleness.
    static let ticksBetweenSessionTouches = 60

    func touchOpenSessions() {
        guard !openSessions.isEmpty, let sent = coordinator?.streamStatistics.bytesSent else { return }
        let now = Date()
        for (id, var open) in openSessions {
            open.lastSeen = now
            open.bytes = max(0, sent - open.bytesAtStart)
            openSessions[id] = open
        }
        saveOpenSessions()
    }

    /// The failure is silent: a sleeping display still streams healthy black frames. Only about displays; an application or window renders regardless of panel power.
    func screenNotice() -> ScreenNotice? {
        let locked = Self.isScreenLocked
        let capturedDisplay = capturedDisplayID.map(Self.displayState)
        // The window list is read only when nothing above it already decides the notice.
        let prompt = !locked && capturedDisplay == nil && promptOutsidePictureWindow != nil
        return ScreenNotice.current(isLocked: locked, capturedDisplay: capturedDisplay, promptOutsidePicture: prompt)
    }

    private var capturedDisplayID: CGDirectDisplayID? {
        guard case .display(let id)? = capturingSource else { return nil }
        return id
    }

    /// Gone rather than dark: online separates a sleeping display (a tap away) from a shut lid with no external screen.
    private nonisolated static func displayState(_ id: CGDirectDisplayID) -> ScreenNotice.DisplayState {
        guard CGDisplayIsOnline(id) != 0 else { return .offline }
        return .online(awake: CGDisplayIsAsleep(id) == 0 && CGDisplayIsActive(id) != 0)
    }

    /// The phone's unlock sheet shows the display being captured, else the main one. A prompt's display is where its window is.
    private func screenNoticePayload(_ notice: ScreenNotice) -> NoticePayload {
        let isPrompt = notice == .promptOutsidePicture
        return notice.payload(
            lockedDisplayID: capturedDisplayID ?? CGMainDisplayID(),
            promptDisplayID: isPrompt ? promptOutsidePictureWindow.map(Self.display(containing:)) : nil,
            promptText: isPrompt ? promptOutsidePictureText : nil
        )
    }

    nonisolated static var isScreenLocked: Bool {
        guard let session = CGSessionCopyCurrentDictionary() as? [String: Any] else { return false }
        return session["CGSSessionScreenIsLocked"] as? Bool ?? false
    }

    /// The fresh-install failure: without Screen Recording macOS refuses the stream silently on both ends, so only the host can say why. Announced once per problem; the record is per-process because a grant needs a relaunch.
    func announceCaptureProblem(_ error: CaptureError) {
        guard let notice = error.clientNotice, let message = notice.message else { return }
        guard message != announcedCaptureProblem else { return }
        announcedCaptureProblem = message
        server?.broadcastNotice(notice)
        record("Told the connected device why there is no picture.", level: .warning)
    }

    /// The feed names the cause in the Mac's language; the phone is sent the wire English.
    private static func screenNotVisible(because notice: ScreenNotice) -> LocalizedStringResource {
        switch notice {
        case .locked: "Screen not visible · This Mac is locked."
        case .displayDisconnected: "Screen not visible · That display is no longer connected. Choose another from Sources."
        case .asleep: "Screen not visible · This Mac's screen is asleep."
        case .promptOutsidePicture: "Screen not visible · This Mac is asking for a password in a window this picture does not show. Choose the whole screen from Sources."
        }
    }

    func startScreenWatch() {
        guard screenWatchTask == nil else { return }
        screenWatchTask = Task { [weak self] in
            var announced: ScreenNotice?
            var announcedPayload: NoticePayload?
            var announcedTo = 0
            var ticks = 0
            while !Task.isCancelled {
                guard let self else { return }

                ticks += 1
                if ticks % Self.ticksBetweenSessionTouches == 0 { self.touchOpenSessions() }

                let notice = self.screenNotice()
                // By payload, not notice: a prompt's words can be read only a moment after its window appears.
                let payload = notice.map(self.screenNoticePayload)
                // Also when a phone joins: notices are sent only on change.
                let clients = self.connectedClients.count
                if payload != announcedPayload || clients != announcedTo {
                    let wasSayingSomething = announced != nil
                    let isNewNotice = notice != announced
                    announced = notice
                    announcedPayload = payload
                    announcedTo = clients
                    self.server?.broadcastNotice(payload ?? NoticePayload(message: nil))
                    if isNewNotice, let notice {
                        self.record(Self.screenNotVisible(because: notice), level: .warning)
                    } else if isNewNotice, wasSayingSomething {
                        self.record("Screen visible again")
                    }
                }
                // One second: a lock reached the phone after its password field did, and the keyboard opened before the unlock sheet.
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    func stopScreenWatch() {
        screenWatchTask?.cancel()
        screenWatchTask = nil
    }

    func endSession(id: String) {
        HostTelemetry.sessionEnded(
            clientID: id,
            bytesSent: Int64(max(0, (coordinator?.streamStatistics.bytesSent ?? 0) - (openSessions[id]?.bytesAtStart ?? 0))),
            droppedFrames: coordinator?.streamStatistics.dropped ?? 0,
            directPathKind: directPathKind,
            directPath: coordinator?.directPathFacts.map { facts in
                var facts = facts
                if facts.portMapping == .notAsked, let asked = server?.quicPortMapping.result { facts.portMapping = asked }
                return facts
            }
        )
        guard let open = openSessions.removeValue(forKey: id) else {
            hostLog.notice("session closed for \(id, privacy: .public) with nothing open for it")
            return
        }
        let sent = coordinator?.streamStatistics.bytesSent ?? open.bytesAtStart
        sessions.insert(
            HostSessionRecord(
                deviceName: open.deviceName,
                started: open.started,
                ended: Date(),
                bytes: max(0, sent - open.bytesAtStart)
            ),
            at: 0
        )
        if sessions.count > Self.maxSessions {
            sessions.removeLast(sessions.count - Self.maxSessions)
        }
        saveOpenSessions()
        saveSessions()
        hostLog.notice("session recorded · \(self.sessions.count, privacy: .public) kept")
    }

    /// Held while at least one client is connected, released when the last one disconnects: the
    /// display stays lit so ScreenCaptureKit does not turn a healthy stream into black frames.
    func acquireSleepAssertion() {
        guard sleepAssertionID == 0 else { return }
        let reason = "Peering session active" as CFString
        let result = IOPMAssertionCreateWithName(
            kIOPMAssertionTypeNoDisplaySleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            reason,
            &sleepAssertionID
        )
        if result != kIOReturnSuccess {
            hostLog.notice("could not acquire sleep assertion (IOReturn \(result, privacy: .public))")
        }
    }

    /// The assertion only keeps a lit display lit; a display slept overnight stays dark when a phone connects.
    func wakeDisplayIfAsleep() {
        guard CGDisplayIsAsleep(CGMainDisplayID()) != 0 else { return }
        var assertionID: IOPMAssertionID = 0
        IOPMAssertionDeclareUserActivity(
            "Peering connection" as CFString,
            kIOPMUserActiveLocal,
            &assertionID
        )
        hostLog.notice("display was asleep; declared user activity to wake it")
    }

    func releaseSleepAssertion() {
        guard sleepAssertionID != 0 else { return }
        IOPMAssertionRelease(sleepAssertionID)
        sleepAssertionID = 0
    }

    /// Idle sleep only (caffeinate -i): the lid-close switch is the user own preference.
    func setAgentActivity(_ active: Bool) {
        if active {
            guard agentSleepAssertionID == 0 else { return }
            let result = IOPMAssertionCreateWithName(
                kIOPMAssertionTypePreventUserIdleSystemSleep as CFString,
                IOPMAssertionLevel(kIOPMAssertionLevelOn),
                "Peering is running an agent" as CFString,
                &agentSleepAssertionID
            )
            if result != kIOReturnSuccess {
                hostLog.notice("could not acquire the agent sleep assertion (IOReturn \(result, privacy: .public))")
            }
        } else {
            guard agentSleepAssertionID != 0 else { return }
            IOPMAssertionRelease(agentSleepAssertionID)
            agentSleepAssertionID = 0
        }
    }
}
