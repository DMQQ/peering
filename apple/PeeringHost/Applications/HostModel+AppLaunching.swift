import AppKit
import RemoteCore

// MARK: - Launching and raising applications

extension HostModel {
    /// SCK composites the windows of an application wherever they are, but input hits whatever is genuinely at those coordinates, so the app is raised first.
    /// .activateAllWindows because InputTransform is the union of every window. Moves the app in front of the Mac user, and switches Spaces if needed.
    func raiseSource(for source: CaptureSource) async {
        guard let pid = Self.owningProcess(of: source),
              let running = NSRunningApplication(processIdentifier: pid)
        else { return }

        guard case .window(let id) = source else {
            await bringToFront(running)
            return
        }
        // That window in particular: activating the app does not choose between its windows, and does nothing for an app already in front.
        // Retried over the next second: a window just created has no final frame yet, and the first window of a launch does not exist when the switch returns.
        if await !bringToFront(running, raising: id) {
            let windows = ApplicationWindows(pid: pid)
            Task { @MainActor [weak self] in
                for _ in 0..<5 {
                    try? await Task.sleep(for: .milliseconds(220))
                    guard let self, capturingSource == source else { return }
                    if await Accessibility.ask(pid, { windows.raise(id) }) { return }
                }
            }
        }
    }

    /// A single window needs this too: clicking the prompt of a captured terminal otherwise typed into whatever window was over it.
    /// The window list, not the catalogue: its answer cannot go stale when a window is dragged.
    nonisolated static func owningProcess(of source: CaptureSource) -> pid_t? {
        switch source {
        case .application(let pid):
            return pid
        case .window(let id):
            guard let info = CGWindowListCopyWindowInfo([.optionIncludingWindow], id) as? [[String: Any]]
            else { return nil }
            return info.first?[kCGWindowOwnerPID as String] as? pid_t
        case .display, .mosaic:
            // Nothing to raise: a display is every application at once, and a mosaic is a
            // composition of several, each of which is drawn where it was left.
            return nil
        }
    }

    /// activate is a request the window server may refuse for a menu-bar app with no user behind it (cooperative since macOS 14).
    /// Both: activate makes it the frontmost process (menu bar, Dock, Cmd-Tab); the AX frontmost attribute brings its windows forward.
    /// The app and its window in one piece of work: in two, a second app asked for in between could end up behind the first one's window.
    /// - Returns: false when the window named was not found.
    @discardableResult
    func bringToFront(_ application: NSRunningApplication, raising windowID: CGWindowID? = nil) async -> Bool {
        application.activate(options: [.activateAllWindows])
        let windows = ApplicationWindows(pid: application.processIdentifier)
        return await Accessibility.ask(windows.pid) {
            windows.bringForward()
            return windowID.map(windows.raise) ?? true
        }
    }

    /// What clicking the app in the Mac's Dock does, minimised windows included, without changing what is cast.
    func raiseApplication(bundleIdentifier: String, windowID: CGWindowID?) async {
        guard let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier)
            .first(where: { $0.activationPolicy == .regular })
        else {
            record("Could not bring up an app that is not running", level: .failure)
            return
        }
        let windows = ApplicationWindows(pid: running.processIdentifier)
        if windowID == nil {
            await Accessibility.ask(windows.pid) { windows.showMinimized() }
        }
        if await !bringToFront(running, raising: windowID) {
            record("Could not find that window to bring up", level: .failure)
        }
    }

    /// Executable paths never cross the network.
    func launchApplication(bundleIdentifier: String) {
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.-")
        guard !bundleIdentifier.isEmpty,
              bundleIdentifier.utf8.count <= 255,
              bundleIdentifier.unicodeScalars.allSatisfy({ allowed.contains($0) }),
              let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier)
        else {
            record("Could not launch application: invalid or unavailable bundle identifier", level: .failure)
            return
        }

        if let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier)
            .first(where: { $0.activationPolicy == .regular }) {
            let target = launchTargetDisplayID
            Task { @MainActor [weak self] in
                await self?.bringToFront(running)
                guard let self else { return }
                if let target {
                    await self.relocateLaunchedApplication(running, toDisplay: target)
                }
                self.switchToLaunchedApplication(running)
            }
            return
        }

        let target = launchTargetDisplayID
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        NSWorkspace.shared.openApplication(at: url, configuration: configuration) { [weak self] application, error in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if let error {
                    self.record("Could not launch application: \(error.localizedDescription)", level: .failure)
                    return
                }
                guard let application else {
                    self.record("Application launched but no running process was returned", level: .failure)
                    return
                }
                self.record("Opened \(application.localizedName ?? bundleIdentifier)")
                // Asked for directly: activates = true is a request macOS stopped guaranteeing in 14, and again after the windows exist.
                await self.bringToFront(application)
                self.coordinator?.refreshCatalog()
                if let target {
                    await self.relocateLaunchedApplication(application, toDisplay: target)
                }
                await self.bringToFront(application)
                self.switchToLaunchedApplication(application)
            }
        }
    }

    /// The display the client is looking at, since a launch otherwise opens on the built-in screen. Falls back to a phone-requested display if one exists.
    var launchTargetDisplayID: UInt32? {
        if case .display(let id) = capturingSource { return id }
        return virtualDisplays.firstDisplayID
    }

    /// Spaces pair windows with displays: moving a window onto another display joins the Space it is showing, so no Space switch is needed.
    /// Polled: a launch completion can precede the app having a window.
    func relocateLaunchedApplication(_ application: NSRunningApplication, toDisplay displayID: UInt32) async {
        let windows = ApplicationWindows(pid: application.processIdentifier)
        for attempt in 0..<20 {
            let bounds = CGDisplayBounds(displayID)
            if await Accessibility.ask(windows.pid, { windows.move(onto: bounds) }) { return }
            if attempt < 19 {
                try? await Task.sleep(for: .milliseconds(150))
            }
        }
    }

    func switchToLaunchedApplication(_ application: NSRunningApplication) {
        guard let coordinator else {
            record("Application opened; capture is not connected", level: .warning)
            return
        }
        let source = CaptureSource.application(application.processIdentifier)

        // Waited for, then switched to once: a launch completion can precede the first capturable window, and a switch asked for on each look took the running capture down every time (twelve display restarts in fifteen seconds).
        Task { [weak self, weak coordinator] in
            guard let self, let coordinator else { return }
            var failure: Error?
            do {
                if try await coordinator.switchOnceCapturable(source) {
                    // Or the phone is shown an app its list does not have, above all one that was already running.
                    coordinator.refreshCatalog(immediate: true)
                    return
                }
            } catch {
                failure = error
            }
            if let failure { Analytics.failed(failure, in: .appLaunching) }
            let message: LocalizedStringResource = failure.map(HostFailureText.resource(for:))
                ?? "The application did not expose a capturable window."
            await MainActor.run { self.record("Could not switch to application: \(message)", level: .failure) }
        }
    }
}
