import Foundation
import PeeringKit
import RemoteCore
import SwiftUI
import UIKit
import UserNotifications
import os

private let notifierLog = Logger(subsystem: "pl.dmq.peering", category: "notifications")

/// Puts ``SessionAwareness``'s banners up and takes them back. A singleton because notification permission belongs to the app.
@MainActor
final class SessionNotifier {
    static let shared = SessionNotifier()
    static let remoteTokenChangedName = Notification.Name("pl.dmq.peering.remoteTokenChanged")

    private var hasPreparedForConnect = false
    private var ask = NotificationAsk()
    /// Whether a connecting or reconnecting screen covers the app. Given by the model, whose views the covers are.
    private var isCoverUp: @MainActor () -> Bool = { false }
    private var isWatchingCover = false
    private(set) var remoteToken: Data?
    /// Kept rather than dropped: a phone that never registered looks exactly like a Mac that never sent anything, and this is the only evidence. Shown in Settings.
    private(set) var remoteTokenFailure: String?

    private var registrationBackoff = PushRegistrationBackoff()
    private var registrationRetry: Task<Void, Never>?

    private init() {}

    // MARK: - Permission

    /// At a dial or a new shell. Nothing is asked here: the system's alert landed on the connecting screen of the very first dial, before the app had anything to tell. An answer already given is still read, so notifications turned on in Settings apply this time.
    func prepareForFirstConnect(isCoverUp: (@MainActor () -> Bool)? = nil) {
        if let isCoverUp { self.isCoverUp = isCoverUp }
        guard !hasPreparedForConnect else { return }
        hasPreparedForConnect = true
        registerWhereAllowed()
    }

    /// The app has something a notification would tell: a terminal or an agent waiting for an answer, or a banner that had to go unsent. This is when the question means something, so it is put now, or as soon as the app is in front with no cover over it.
    func somethingToTell() {
        ask.somethingToTell()
        askIfDue(isAppInFront: isForeground)
    }

    private func askIfDue(isAppInFront: Bool) {
        guard ask.isOwed else { return }
        let isCoverUp = isCoverUp()
        if ask.take(isAppInFront: isAppInFront, isCoverUp: isCoverUp) {
            Task { await askForPermission() }
        } else if isCoverUp, !isWatchingCover {
            // Watched only while the question is held back, so the cover leaving is what puts it.
            isWatchingCover = true
            withObservationTracking { _ = self.isCoverUp() } onChange: { [weak self] in
                Task { @MainActor in
                    guard let self else { return }
                    self.isWatchingCover = false
                    self.askIfDue(isAppInFront: self.isForeground)
                }
            }
        }
    }

    private func askForPermission() async {
        let center = UNUserNotificationCenter.current()
        guard await center.notificationSettings().authorizationStatus == .notDetermined else { return }
        do {
            if try await center.requestAuthorization(options: [.alert, .sound]) {
                UIApplication.shared.registerForRemoteNotifications()
            }
        } catch {
            Analytics.failed(error, in: .notification)
            notifierLog.error("could not ask for notification permission: \(String(describing: error), privacy: .public)")
        }
    }

    /// From the settings row. iOS lists the app under Notifications only once it has asked, so before that the question itself is the only way to turn them on.
    func changePermission() async {
        if await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .notDetermined {
            await askForPermission()
        } else if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
            await UIApplication.shared.open(url)
        }
    }

    /// Read from the system wherever wanted and never cached: the user toggles it in iOS Settings without this process seeing it.
    func refreshAuthorization() async -> Bool {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        return settings.authorizationStatus == .authorized
    }

    /// Every time the app comes to the front: permission granted in Settings, or a network that has come back, would otherwise change nothing until relaunch.
    func registerIfAuthorised() {
        registerWhereAllowed()
        guard ask.isOwed else { return }
        Task { [weak self] in
            try? await Task.sleep(for: Self.returnSettle)
            guard let self else { return }
            self.askIfDue(isAppInFront: self.isForeground)
        }
    }

    /// A session iOS closed while the app was away is dialled again up to a second after the return, and a question owed from then must find that dial under way, not arrive ahead of its reconnecting screen.
    private static let returnSettle: Duration = .milliseconds(1500)

    private func registerWhereAllowed() {
        Task {
            if await refreshAuthorization() { UIApplication.shared.registerForRemoteNotifications() }
        }
    }

    func remoteTokenDidChange(_ token: Data) {
        remoteToken = token
        remoteTokenFailure = nil
        registrationBackoff.succeeded()
        registrationRetry?.cancel()
        registrationRetry = nil
        NotificationCenter.default.post(name: Self.remoteTokenChangedName, object: nil)
    }

    func remoteTokenDidFail(_ error: Error) {
        remoteToken = nil
        remoteTokenFailure = error.localizedDescription
        notifierLog.error("could not register for push: \(error.localizedDescription, privacy: .public)")
        let delay = registrationBackoff.failed()
        registrationRetry?.cancel()
        registrationRetry = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled else { return }
            self?.registerWhereAllowed()
        }
    }

    // MARK: - Banners

    /// Withdraws before posting, so nothing in Notification Center claims a state the session has left.
    func sessionMoved(
        from previous: ClientSession.Phase,
        to phase: ClientSession.Phase,
        hostName: String,
        hostID: String? = nil,
        deliberate: Bool,
        resuming: Bool = false
    ) {
        switch phase {
        case .connecting, .handshaking:
            retract([.connectionEnded, .awaitingPairingCode])
        case .confirming:
            retract([.connectionEnded])
        case .ready:
            retract([.awaitingPairingCode, .connectionEnded])
        case .idle, .failed, .disconnected:
            break
        }

        guard let notification = SessionAwareness.notification(
            from: previous,
            to: phase,
            hostName: hostName,
            hostID: hostID,
            deliberate: deliberate,
            resuming: resuming
        ) else { return }

        post(notification)
    }

    /// Called when the app returns to the front: a banner behind the screen describes a moment that has passed.
    func retractAll() {
        AgentApprovalNotifier.shared.retractAll()
        retract(SessionAwareness.Kind.allCases)
    }

    private var isForeground: Bool { UIApplication.shared.applicationState == .active }

    /// A phone in front gets the in-app card whatever the Mac pushes, because iOS presents no notification to an app that is open. In the background the Mac's own push is the one that arrives, and a local one would be the second.
    func shouldAnnounceTerminal(hostPushesWhileConnected: Bool) -> Bool {
        isForeground || !hostPushesWhileConnected || remoteToken == nil
    }

    /// The in-app attention badge updates on every plan; the banner needs the plan (or a LAN session), the app not frontmost, and permission.
    /// The Mac also sends this message over the relay and APNs to the registered token, which is what stays reliable while PiP keeps the channel connected but iOS suspends the process; this local route is the fallback with no token.
    /// `macName` is the second line: two Macs can both have a shell called `prod`, and this is read on a locked screen.
    func terminalNeedsAttention(
        _ message: String,
        sessionID: UUID,
        name: String? = nil,
        macName: String? = nil,
        isSSH: Bool = false
    ) {
        somethingToTell()
        guard !isForeground else {
            InAppBanner.shared.post(InAppBannerItem(
                symbol: "terminal.fill",
                title: name ?? String(localized: "Terminal"),
                summary: String(localized: "Needs you"),
                body: message,
                needsYou: true,
                target: isSSH ? .sshTerminal(sessionID) : .terminal(sessionID),
                openLabel: "Open terminal"
            ))
            return
        }
        let content = UNMutableNotificationContent()
        content.title = String(localized: "Terminal needs you")
        content.body = macName.map { "\($0): \(message)" } ?? message
        content.sound = .default
        deliver(content, identifier: "peering-terminal-\(sessionID.uuidString)")
    }

    /// `terminalNeedsAttention` says nothing while the app is in front and the Mac's detector will not fire again for the same prompt, so leaving the screen is the last chance to say so.
    /// The sentence is the Mac's own, so two banners about one state do not read as two features.
    func terminalStillWaiting(
        _ kind: TerminalAttentionKind,
        name: String,
        sessionID: UUID,
        macName: String?
    ) {
        let noun = kind == .password ? String(localized: "a password") : "confirmation"
        terminalNeedsAttention(
            String(localized: "Terminal \u{201C}\(name)\u{201D} is waiting for \(noun)."),
            sessionID: sessionID,
            name: name,
            macName: macName
        )
    }

    /// A command that took a while has returned to the prompt. No `terminalStillWaiting` counterpart: nothing waits on an answer.
    /// The local route is the fallback when no APNs token exists.
    func terminalFinishedWork(_ message: String, sessionID: UUID, name: String? = nil, macName: String? = nil) {
        somethingToTell()
        guard !isForeground else {
            InAppBanner.shared.post(InAppBannerItem(
                symbol: "checkmark.circle.fill",
                title: name ?? String(localized: "Terminal"),
                summary: String(localized: "Finished"),
                body: message,
                needsYou: false,
                target: .terminal(sessionID),
                openLabel: "Open terminal"
            ))
            return
        }
        let content = UNMutableNotificationContent()
        content.title = String(localized: "Terminal finished")
        content.body = macName.map { "\($0): \(message)" } ?? message
        content.sound = .default
        deliver(content, identifier: "peering-terminal-finished-\(sessionID.uuidString)")
    }

    private func post(_ notification: SessionAwareness.Notification) {
        // A banner about the screen the user is looking at is noise, and iOS would not present it anyway.
        guard UIApplication.shared.applicationState != .active else { return }
        somethingToTell()

        let content = UNMutableNotificationContent()
        content.title = notification.title
        content.body = HostWireText.localized(notification.body)
        // Sound for the two that can arrive with the phone in a pocket; "Connected" confirms something the user just did.
        content.sound = notification.kind == .connected ? nil : .default

        deliver(content, identifier: notification.identifier)
    }

    /// Permission is read here, not by callers, so it is current: a user who turns notifications on in Settings must be reached by the next shell without a relaunch.
    /// Nothing is scheduled: each is about something that just happened.
    private func deliver(_ content: UNMutableNotificationContent, identifier: String) {
        Task {
            guard await refreshAuthorization() else { return }
            do {
                try await UNUserNotificationCenter.current().add(
                    UNNotificationRequest(identifier: identifier, content: content, trigger: nil)
                )
            } catch {
                Analytics.failed(error, in: .notification)
                notifierLog.error("could not post \(identifier, privacy: .public): \(String(describing: error), privacy: .public)")
            }
        }
    }

    /// Both lists: a request added but not yet delivered sits in pending and would arrive at the wrong moment.
    /// By prefix: an identifier is `kind.hostID`, and a session coming up retires the pairing-code banner of any Mac, including one this end can no longer name.
    private func retract(_ kinds: [SessionAwareness.Kind]) {
        guard !kinds.isEmpty else { return }
        let prefixes = kinds.map(\.identifier)
        let center = UNUserNotificationCenter.current()
        Task {
            let delivered = await center.deliveredNotifications()
            let pending = await center.pendingNotificationRequests()
            let owned = (delivered.map(\.request.identifier) + pending.map(\.identifier))
                .filter { identifier in prefixes.contains { identifier.hasPrefix($0) } }
            guard !owned.isEmpty else { return }
            center.removeDeliveredNotifications(withIdentifiers: owned)
            center.removePendingNotificationRequests(withIdentifiers: owned)
        }
    }
}
