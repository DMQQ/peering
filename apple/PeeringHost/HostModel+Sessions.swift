import CoreGraphics
import Foundation
import PeeringKit
import RemoteCore
import os

private let hostLog = Logger(subsystem: "pl.dmq.peering.host", category: "session")

// MARK: - Sessions

extension HostModel {
    func adoptAbandonedSessions() {
        for abandoned in sessionHistory.adoptAbandoned() {
            record(
                "\(abandoned.deviceName) was still connected when the host last stopped",
                level: .warning
            )
        }
    }

    func beginSession(id: String, name: String) {
        sessionHistory.begin(id: id, deviceName: name, bytesSent: coordinator?.streamStatistics.bytesSent)
        HostTelemetry.sessionStarted(clientID: id, droppedFrames: coordinator?.streamStatistics.dropped ?? 0)
        hostLog.notice("session opened for \(id, privacy: .public)")
    }

    /// The screen watch ticks once a second, so an abandoned session's end time is at most this many seconds stale. UserDefaults writes cost more than a minute's staleness.
    static let ticksBetweenSessionTouches = 60

    func touchOpenSessions() {
        guard let sent = coordinator?.streamStatistics.bytesSent else { return }
        sessionHistory.touch(bytesSent: sent)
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
    private func screenNoticePayload(_ notice: ScreenNotice) async -> NoticePayload {
        let isPrompt = notice == .promptOutsidePicture
        return notice.payload(
            lockedDisplayID: capturedDisplayID ?? CGMainDisplayID(),
            promptDisplayID: isPrompt ? promptOutsidePictureWindow.map(Self.display(containing:)) : nil,
            promptText: isPrompt ? await promptOutsidePictureText() : nil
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
                var payload: NoticePayload?
                if let notice { payload = await self.screenNoticePayload(notice) }
                guard !Task.isCancelled else { return }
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
        let sent = coordinator?.streamStatistics.bytesSent
        HostTelemetry.sessionEnded(
            clientID: id,
            bytesSent: Int64(max(0, (sent ?? 0) - (sessionHistory.bytesAtStart(of: id) ?? 0))),
            droppedFrames: coordinator?.streamStatistics.dropped ?? 0,
            directPathKind: directPathKind,
            directPath: coordinator?.directPathFacts.map { facts in
                var facts = facts
                if facts.portMapping == .notAsked, let asked = server?.quicPortMapping.result { facts.portMapping = asked }
                return facts
            }
        )
        guard sessionHistory.end(id: id, bytesSent: sent) else {
            hostLog.notice("session closed for \(id, privacy: .public) with nothing open for it")
            return
        }
        hostLog.notice("session recorded · \(self.sessionHistory.records.count, privacy: .public) kept")
    }
}
