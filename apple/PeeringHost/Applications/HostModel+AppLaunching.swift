import AppKit
import ApplicationServices
import RemoteCore

// MARK: - Launching and raising applications

extension HostModel {
    /// SCK composites the windows of an application wherever they are, but input hits whatever is genuinely at those coordinates, so the app is raised first.
    /// .activateAllWindows because InputTransform is the union of every window. Moves the app in front of the Mac user, and switches Spaces if needed.
    func raiseSource(for source: CaptureSource) {
        guard let pid = Self.owningProcess(of: source),
              let running = NSRunningApplication(processIdentifier: pid)
        else { return }

        bringToFront(running)

        // Then that window in particular: activating the app does not choose between its windows, and does nothing for an app already in front.
        if case .window(let id) = source {
            // Retried over the next second: a window just created has no final frame yet, and the first window of a launch does not exist when the switch returns.
            if !focusWindow(id, ofProcess: pid) {
                Task { @MainActor [weak self] in
                    for _ in 0..<5 {
                        try? await Task.sleep(for: .milliseconds(220))
                        guard let self, capturingSource == source else { return }
                        if focusWindow(id, ofProcess: pid) { return }
                    }
                }
            }
        }
    }

    /// Found by frame: the AX window identifier is not the window server CGWindowID, but both agree on the frame (points, top-left origin).
    @discardableResult
    private func focusWindow(_ windowID: CGWindowID, ofProcess pid: pid_t) -> Bool {
        guard let window = Self.accessibilityWindow(windowID, ofProcess: pid) else { return false }
        AXUIElementPerformAction(window, kAXRaiseAction as CFString)
        AXUIElementSetAttributeValue(
            Self.axApplication(pid), kAXFocusedWindowAttribute as CFString, window
        )
        return true
    }

    /// The default timeout is seconds per call, on the main actor: a hung app froze the host with it.
    static func axApplication(_ pid: pid_t) -> AXUIElement {
        let element = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(element, 0.25)
        return element
    }

    static func accessibilityWindow(_ windowID: CGWindowID, ofProcess pid: pid_t) -> AXUIElement? {
        let appElement = Self.axApplication(pid)
        var ref: CFTypeRef?
        guard let target = Self.windowFrame(windowID),
              AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &ref) == .success,
              let elements = ref as? [AXUIElement]
        else { return nil }

        // By frame, falling back to name: a window not yet placed is at its creation frame.
        let byFrame = elements.first { element in
            guard let frame = Self.frame(of: element) else { return false }
            // Half a point of slack: neither API rounds a window's edges the same way, and the same
            // window read twice is otherwise two different rectangles.
            return abs(frame.minX - target.minX) < 0.5
                && abs(frame.minY - target.minY) < 0.5
                && abs(frame.width - target.width) < 0.5
                && abs(frame.height - target.height) < 0.5
        }
        let title = (CGWindowListCopyWindowInfo([.optionIncludingWindow], windowID) as? [[String: Any]])?
            .first?[kCGWindowName as String] as? String
        let byName = title.flatMap { name -> AXUIElement? in
            guard !name.isEmpty else { return nil }
            let matches = elements.filter { element in
                var value: CFTypeRef?
                guard AXUIElementCopyAttributeValue(element, kAXTitleAttribute as CFString, &value)
                        == .success
                else { return false }
                return (value as? String) == name
            }
            // Only when it is unambiguous: two windows with the same name are two windows this
            // cannot tell apart, and raising the wrong one is worse than raising neither.
            return matches.count == 1 ? matches[0] : nil
        }
        return byFrame ?? byName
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
    func bringToFront(_ application: NSRunningApplication) {
        application.activate(options: [.activateAllWindows])
        let element = Self.axApplication(application.processIdentifier)
        AXUIElementSetAttributeValue(element, kAXFrontmostAttribute as CFString, kCFBooleanTrue)
    }

    /// What clicking the app in the Mac's Dock does, minimised windows included, without changing what is cast.
    func raiseApplication(bundleIdentifier: String, windowID: CGWindowID?) {
        guard let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier)
            .first(where: { $0.activationPolicy == .regular })
        else {
            record("Could not bring up an app that is not running", level: .failure)
            return
        }
        let pid = running.processIdentifier
        if windowID == nil {
            var ref: CFTypeRef?
            let element = Self.axApplication(pid)
            if AXUIElementCopyAttributeValue(element, kAXWindowsAttribute as CFString, &ref) == .success,
               let windows = ref as? [AXUIElement] {
                for window in windows { AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanFalse) }
            }
        }
        bringToFront(running)
        if let windowID, !focusWindow(windowID, ofProcess: pid) {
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
            bringToFront(running)
            let target = launchTargetDisplayID
            Task { @MainActor [weak self] in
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
                self.bringToFront(application)
                self.coordinator?.refreshCatalog()
                if let target {
                    await self.relocateLaunchedApplication(application, toDisplay: target)
                }
                self.bringToFront(application)
                self.switchToLaunchedApplication(application)
            }
        }
    }

    /// The display the client is looking at, since a launch otherwise opens on the built-in screen. Falls back to a phone-requested display if one exists.
    var launchTargetDisplayID: UInt32? {
        if case .display(let id) = capturingSource { return id }
        return managedVirtualDisplays.first?.displayID
    }

    /// Spaces pair windows with displays: moving a window onto another display joins the Space it is showing, so no Space switch is needed.
    /// Polled: a launch completion can precede the app having a window.
    func relocateLaunchedApplication(_ application: NSRunningApplication, toDisplay displayID: UInt32) async {
        for attempt in 0..<20 {
            if relocateWindows(ofPID: application.processIdentifier, toDisplay: displayID) { return }
            if attempt < 19 {
                try? await Task.sleep(for: .milliseconds(150))
            }
        }
    }

    func relocateWindows(ofPID pid: pid_t, toDisplay displayID: UInt32) -> Bool {
        var ref: CFTypeRef?
        let appElement = Self.axApplication(pid)
        guard AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &ref) == .success,
              let windows = ref as? [AXUIElement], !windows.isEmpty
        else { return false }

        let bounds = CGDisplayBounds(displayID)
        for (index, window) in windows.enumerated() {
            var settable: DarwinBoolean = false
            guard AXUIElementIsAttributeSettable(window, kAXPositionAttribute as CFString, &settable) == .success,
                  settable.boolValue
            else { continue }

            var size = CGSize.zero
            var sizeRef: CFTypeRef?
            if AXUIElementCopyAttributeValue(window, kAXSizeAttribute as CFString, &sizeRef) == .success,
               let sizeValue = sizeRef, CFGetTypeID(sizeValue) == AXValueGetTypeID() {
                AXValueGetValue(sizeValue as! AXValue, .cgSize, &size)
            }

            // Cascaded so windows do not stack, and clamped so a window sized for the Mac does not spill off a small virtual display.
            let offset = CGFloat(index) * 24
            let maxX = max(bounds.minX, bounds.maxX - size.width)
            let maxY = max(bounds.minY, bounds.maxY - size.height)
            var origin = CGPoint(
                x: min(bounds.minX + 40 + offset, maxX),
                y: min(bounds.minY + 40 + offset, maxY)
            )

            guard let value = AXValueCreate(.cgPoint, &origin) else { continue }
            AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, value)
        }
        return true
    }

    func switchToLaunchedApplication(_ application: NSRunningApplication) {
        guard let coordinator else {
            record("Application opened; capture is not connected", level: .warning)
            return
        }
        let source = CaptureSource.application(application.processIdentifier)

        // Polled: a launch completion can precede the first capturable window.
        Task { [weak self, weak coordinator] in
            guard let self, let coordinator else { return }
            var lastError: Error?
            for attempt in 0..<20 {
                do {
                    try await coordinator.switchSource(source)
                    // Or the phone is shown an app its list does not have, above all one that was already running.
                    coordinator.refreshCatalog(immediate: true)
                    return
                } catch {
                    lastError = error
                    if attempt < 19 {
                        try? await Task.sleep(for: .milliseconds(150))
                    }
                }
            }
            if let lastError { Analytics.failed(lastError, in: .appLaunching) }
            let message: LocalizedStringResource = lastError.map(HostFailureText.resource(for:))
                ?? "The application did not expose a capturable window."
            await MainActor.run { self.record("Could not switch to application: \(message)", level: .failure) }
        }
    }
}
