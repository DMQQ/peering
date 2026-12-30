import PeeringKit
import os
import UserNotifications
import RemoteCore
import SwiftUI
import UIKit

private let linkLog = Logger(subsystem: "pl.dmq.peering", category: "links")

final class OrientationLock {
    static let shared = OrientationLock()
    private init() {}
    var allowed: UIInterfaceOrientationMask = UIDevice.current.userInterfaceIdiom == .pad
        ? .all
        : .portrait
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        supportedInterfaceOrientationsFor window: UIWindow?
    ) -> UIInterfaceOrientationMask {
        OrientationLock.shared.allowed
    }

    func application(
        _ application: UIApplication,
        didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
    ) {
        SessionNotifier.shared.remoteTokenDidChange(deviceToken)
    }

    func application(
        _ application: UIApplication,
        didFailToRegisterForRemoteNotificationsWithError error: Error
    ) {
        // Remote push is the only way a Mac reaches this phone with no session up, and the error is the only evidence of why that never happens, so it is kept.
        SessionNotifier.shared.remoteTokenDidFail(error)
        Analytics.pushRegistrationFailed(error)
    }
}

@main
struct PeeringApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    /// Owned here, not by a view: a connection outlives any screen, and a model created by `HostPickerView` would be destroyed when the picker left the hierarchy, which is when the connection starts being used.
    @State private var model = PeeringApp.makeModel()
    @State private var servers = SSHModel()
    @State private var quickCommands = QuickCommands()
    @State private var router = URLCommandRouter()
    @AppStorage(PreferenceKeys.hasSeenWelcome) private var hasSeenWelcome = false

    @Environment(\.scenePhase) private var scenePhase

    init() {
        PostHogConfiguration.setup()
        DisplayFont.applyToNavigationTitles()
        Analytics.observeSettings()

        #if DEBUG
        if UserDefaults.standard.bool(forKey: "Peering.clearDelivered") {
            UNUserNotificationCenter.current().removeAllDeliveredNotifications()
        }
        #endif
        // First, before any view exists: the crash file must exist before the crash and the last run's report must be filed before this run's can overwrite it. A handler installed later would miss a crash on launch.
        CrashLog.install(subject: "phone")
        DiagnosticLogArchiver.shared.start(subject: "phone")
        UNUserNotificationCenter.current().delegate = NotificationRouter.shared
        AgentApprovalNotifier.shared.registerCategories()
        WatchApprovalBridge.shared.activate()
    }

    /// The pin store is read when the model is built, which happens before `init` runs, so the alarm is wired here.
    private static func makeModel() -> SessionModel {
        PinStoreAlarm.install { status in Task { @MainActor in Analytics.pinStoreUnreadable(status: status) } }
        let model = SessionModel()
        Analytics.hostBuildSource = { [weak model] in model?.hostBuildForEvents }
        // Before the first view: the lock's launch prompt starts from `SecuredRootView.task`.
        DeviceAuthentication.onPromptChange = { [weak model] isUp in model?.lockPromptChanged(isUp: isUp) }
        return model
    }

    private var confirmingBinding: Binding<Bool> {
        Binding(get: { router.confirming != nil }, set: { if !$0 { router.cancelConfirmation() } })
    }

    var body: some Scene {
        WindowGroup {
            SecuredRootView(onLockChange: { router.setLocked($0, model: model, servers: servers) }) {
                ContentView()
            }
                .receivesFilesFromMac()
                .sendsSharedFilesToMac()
                .showsTransferToast()
                .exposesSentCommandsToUITests()
                .alert(router.confirmationTitle, isPresented: confirmingBinding) {
                    Button(router.confirmationButton, role: router.confirmationIsDestructive ? .destructive : nil) {
                        router.confirm(model: model, servers: servers)
                    }
                    Button("Cancel", role: .cancel) {}
                } message: {
                    Text(router.confirmationMessage)
                }
                // iOS bounces a vertical scroll view on both axes. `.basedOnSize` rather than `.never` so views that scroll sideways keep it; set on the root so it reaches every scroll view, sheets included.
                .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
                .environment(model)
                .environment(servers)
                .environment(quickCommands)
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)) { _ in
                    model.memoryWarningReceived()
                    servers.trimMemory()
                }
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.willTerminateNotification)) { _ in
                    LiveActivityShutdown.endEverything()
                }
                .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)) { _ in
                    model.powerStateChanged()
                }
                .task {
                    for await _ in NotificationCenter.default.notifications(
                        named: SessionNotifier.remoteTokenChangedName
                    ) {
                        model.sendPushToken()
                    }
                }
                .task {
                    model.start()
                    await model.readStoreAtLaunch()
                    // Handed over once so Siri and Shortcuts have something to reach: intents cannot read a view hierarchy (see ``IntentHost``).
                    IntentHost.model = model
                    IntentHost.servers = servers
                    IntentHost.commands = router
                    SessionPiP.shared.onActiveChanged = { active in
                        model.pictureInPictureChanged(active: active)
                    }
                    NotificationRoute.deliverPending()
                    // Browsing triggers the local network permission prompt, so it waits for the welcome flow.

                    if hasSeenWelcome {
                        model.startBrowsing()
                    }
                    TerminalActivity.shared.adoptOrphan()
                    AgentChatActivity.shared.adoptOrphan()
                }
                // A screen that locks itself under a live remote desktop looks like a dropped connection.
                .onChange(of: model.hasOpenSession, initial: true) { _, open in
                    UIApplication.shared.isIdleTimerDisabled = open
                }
                // Coming back to the front ends the banners' relevance: a pairing prompt from last night is a claim about the past.
                .onChange(of: scenePhase, initial: true) { _, phase in
                    switch phase {
                    case .active:
                        CrashLog.setForeground(true)
                        model.moveOldClipboardHistory()
                        if SharedUploads.shared.files.isEmpty { SharedUploads.shared.files = SharedInbox.pending() }
                        guard model.backgroundNotice.takesBackgroundReturn() else {
                            model.becameActiveAgain()
                            break
                        }
                        SessionPiP.shared.stop()
                        SessionNotifier.shared.retractAll()
                        model.enteringForeground()
                        Analytics.appOpened(plan: model.entitlement.plan)
                    case .inactive:
                        model.becameInactive()
                    case .background:
                        CrashLog.setForeground(false)
                        DiagnosticLogArchiver.shared.drain()
                        model.leavingForeground()
                        // The few seconds iOS grants before suspending: the session still ends when that runs out (``SessionModel/backgroundTimeExpired()``), but tidy, with the Mac told and the Live Activity taken down.
                        model.enteringBackground()
                    default:
                        break
                    }
                }
                // The widget cannot connect anything itself, since the session, identity and sockets live in this process, so it hands over with one instruction. Live Activity buttons use the same channel.
                .onOpenURL { url in
                    if PairingPayload.isHostLink(url) {
                        let hostID: String
                        do {
                            hostID = try PairingPayload.hostID(from: url.absoluteString)
                        } catch {
                            linkLog.error("Ignored a Mac link that does not parse: \(error.localizedDescription, privacy: .public)")
                            return
                        }
                        router.handleHostLink(hostID: hostID, model: model, servers: servers)
                        return
                    }
                    router.handle(url, model: model, servers: servers)
                }
                .preferredColorScheme(.dark)
        }
    }
}
