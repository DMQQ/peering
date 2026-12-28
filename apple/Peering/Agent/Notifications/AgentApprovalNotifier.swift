import Foundation
import PeeringKit
import UserNotifications
import os

private let approvalLog = Logger(subsystem: "pl.dmq.peering", category: "notifications")

/// Puts an agent's approval request on the Lock Screen with the buttons to answer it, and takes it back once it is answered anywhere.
@MainActor
final class AgentApprovalNotifier {
    static let shared = AgentApprovalNotifier()

    private init() {}

    /// A question's buttons carry its own answers, so each question has a category of its own.
    private var optionCategories: [String: UNNotificationCategory] = [:]

    // MARK: - Categories

    /// At launch, before any action can arrive: the system looks a button's category up in what the app registered, and a question's categories are rebuilt from the notifications still delivered.
    func registerCategories() {
        Task {
            let delivered = await UNUserNotificationCenter.current().deliveredNotifications()
            for notification in delivered {
                let info = notification.request.content.userInfo
                guard let reference = AgentApprovalNotification.Reference(userInfo: info),
                      case .options = reference.layoutForCategory
                else { continue }
                optionCategories[reference.categoryIdentifier] = Self.category(reference.categoryIdentifier, layout: reference.layoutForCategory)
            }
            // The one publish that replaces: what is not rebuilt from a notification still delivered has no banner left to serve, which is how a category nobody retired ever leaves.
            UNUserNotificationCenter.current().setNotificationCategories(Set(ownedCategories))
        }
    }

    /// Merged into what is registered, not set over it: the notification extension registers a pushed question's category from its own process while this one runs, and replacing the set took that question's buttons away.
    private func publishCategories(retiring retired: Set<String> = []) async {
        let center = UNUserNotificationCenter.current()
        let registered = await center.notificationCategories()
        // Read after the wait, during which another question may have been posted.
        let owned = ownedCategories
        let kept = AgentApprovalNotification.categoriesLeftInPlace(
            registered: Set(registered.map(\.identifier)),
            owned: Set(owned.map(\.identifier)),
            retired: retired
        )
        center.setNotificationCategories(Set(owned).union(registered.filter { kept.contains($0.identifier) }))
    }

    private var ownedCategories: [UNNotificationCategory] {
        let fixed = [
            Self.category(AgentApprovalNotification.toolCategory, layout: .allowDeny),
            UNNotificationCategory(
                identifier: AgentApprovalNotification.yesNoCategory,
                actions: AgentApprovalNotification.yesNoActions.map(Self.action),
                intentIdentifiers: [],
                options: []
            ),
            Self.category(AgentApprovalNotification.openCategory, layout: .openOnly),
        ]
        return fixed + [Self.finishedCategory] + optionCategories.values
    }

    /// Buttons need the phone unlocked: they start work on the Mac.
    private static var finishedCategory: UNNotificationCategory {
        UNNotificationCategory(
            identifier: AgentFinishedNotification.category,
            actions: [
                UNNotificationAction(
                    identifier: AgentFinishedNotification.continueIdentifier,
                    title: String(localized: "Continue"),
                    options: [.authenticationRequired]
                ),
                UNTextInputNotificationAction(
                    identifier: AgentFinishedNotification.replyIdentifier,
                    title: String(localized: "Reply"),
                    options: [.authenticationRequired],
                    textInputButtonTitle: String(localized: "Send"),
                    textInputPlaceholder: String(localized: "Message")
                ),
            ],
            intentIdentifiers: [],
            options: []
        )
    }

    private static func category(_ identifier: String, layout: AgentApprovalNotification.Layout) -> UNNotificationCategory {
        UNNotificationCategory(
            identifier: identifier,
            actions: AgentApprovalNotification.actions(for: layout).map(action),
            intentIdentifiers: [],
            options: []
        )
    }

    private static func action(_ action: AgentApprovalNotification.Action) -> UNNotificationAction {
        var options: UNNotificationActionOptions = []
        if action.requiresAuthentication { options.insert(.authenticationRequired) }
        if action.opensApp { options.insert(.foreground) }
        let title: String
        switch action.title {
        case .allow: title = String(localized: "Allow")
        case .deny: title = String(localized: "Deny")
        case .open: title = String(localized: "Open")
        case .yes: title = String(localized: "Yes")
        case .no: title = String(localized: "No")
        case .option(let label): title = label
        }
        return UNNotificationAction(identifier: action.identifier, title: title, options: options)
    }

    // MARK: - Posting

    func post(_ approval: AgentApprovalNotification, sessionTitle: String, hostID: String?, hostName: String?) async {
        SessionNotifier.shared.somethingToTell()
        guard await SessionNotifier.shared.refreshAuthorization() else { return }
        if case .options = approval.layout {
            optionCategories[approval.categoryIdentifier] = Self.category(approval.categoryIdentifier, layout: approval.layout)
            await publishCategories()
        }
        let content = UNMutableNotificationContent()
        content.title = sessionTitle
        content.subtitle = hostName ?? ""
        content.body = approval.bannerBody.isEmpty ? String(localized: "Needs your approval.") : approval.bannerBody
        content.sound = .default
        content.categoryIdentifier = approval.categoryIdentifier
        content.threadIdentifier = approval.sessionID.uuidString
        content.userInfo = approval.userInfo(hostID: hostID, answers: approval.answers)
        content.interruptionLevel = .timeSensitive
        await add(content, identifier: approval.identifier)
    }

    /// The next question of a chain, posted in place of the one just answered.
    func postNextQuestion(_ reference: AgentApprovalNotification.Reference, replacing previous: AgentApprovalNotification.Reference) async {
        optionCategories[previous.categoryIdentifier] = nil
        optionCategories[reference.categoryIdentifier] = Self.category(reference.categoryIdentifier, layout: reference.layoutForCategory)
        await publishCategories(retiring: [previous.categoryIdentifier])
        let identifier = AgentApprovalNotification.identifierPrefix + reference.approvalID
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [identifier])
        let content = UNMutableNotificationContent()
        content.title = IntentHost.model?.agentTitle(reference.sessionID) ?? ""
        content.body = reference.stepBody ?? ""
        content.categoryIdentifier = reference.categoryIdentifier
        content.threadIdentifier = reference.sessionID.uuidString
        content.userInfo = AgentApprovalNotification.Reference.userInfo(for: reference)
        content.interruptionLevel = .timeSensitive
        await add(content, identifier: identifier)
    }

    /// The answer could not reach the Mac, so the request stays open and the person is told, rather than left believing it was answered.
    func postDeliveryFailure(_ reference: AgentApprovalNotification.Reference, sessionTitle: String?) async {
        let content = UNMutableNotificationContent()
        content.title = String(localized: "Your answer did not arrive")
        content.body = sessionTitle.map { String(localized: "Open Peering to answer \($0).") }
            ?? String(localized: "Open Peering to answer.")
        content.sound = .default
        content.categoryIdentifier = AgentApprovalNotification.openCategory
        content.userInfo = AgentApprovalNotification.Reference.userInfo(for: reference)
        content.interruptionLevel = .timeSensitive
        await add(content, identifier: AgentApprovalNotification.identifierPrefix + "failed-" + reference.approvalID)
    }

    private func add(_ content: UNMutableNotificationContent, identifier: String) async {
        do {
            try await UNUserNotificationCenter.current().add(
                UNNotificationRequest(identifier: identifier, content: content, trigger: nil)
            )
        } catch {
            Analytics.failed(error, in: .notification)
            approvalLog.error("could not post \(identifier, privacy: .public): \(String(describing: error), privacy: .public)")
        }
    }

    // MARK: - Taking back

    /// Whatever in this chat is no longer pending has been answered: here, on the Mac or on another phone.
    func retain(pending: Set<String>, in sessionID: UUID) {
        retract { reference in reference.sessionID == sessionID && !pending.contains(reference.approvalID) }
    }

    /// The app in front shows its own card and sheet, so a banner left behind only repeats a question already on screen.
    func retractAll() {
        retract { _ in true }
    }

    func retract(approvalID: String) {
        retract { $0.approvalID == approvalID }
    }

    private func retract(where matches: @escaping @Sendable (AgentApprovalNotification.Reference) -> Bool) {
        let center = UNUserNotificationCenter.current()
        Task { @MainActor in
            let delivered = await center.deliveredNotifications()
            var identifiers: [String] = []
            var retired: Set<String> = []
            for notification in delivered {
                let request = notification.request
                guard AgentApprovalNotification.isApprovalIdentifier(request.identifier),
                      let reference = AgentApprovalNotification.Reference(userInfo: request.content.userInfo),
                      matches(reference)
                else { continue }
                identifiers.append(request.identifier)
                optionCategories[reference.categoryIdentifier] = nil
                retired.insert(reference.categoryIdentifier)
            }
            guard !identifiers.isEmpty else { return }
            center.removeDeliveredNotifications(withIdentifiers: identifiers)
            await publishCategories(retiring: retired)
        }
    }
}
