import AppKit
import RemoteCore

extension HostModel {
    private static func windowNotFound(for action: WindowAction) -> LocalizedStringResource {
        switch action {
        case .close: "Could not find that window to close"
        case .minimize: "Could not find that window to minimize"
        case .zoom: "Could not find that window to zoom"
        }
    }

    private static func windowButtonMissing(for action: WindowAction) -> LocalizedStringResource {
        switch action {
        case .close: "That window has no close button"
        case .minimize: "That window has no minimize button"
        case .zoom: "That window has no zoom button"
        }
    }

    /// Presses a window's close, minimise or zoom button, then refreshes the catalogue so the
    /// phone's list follows.
    func performWindowAction(_ action: WindowAction, windowID: CGWindowID) async {
        guard let pid = Self.owningProcess(of: .window(windowID)) else {
            record(Self.windowNotFound(for: action), level: .failure)
            return
        }
        let windows = ApplicationWindows(pid: pid)
        switch await Accessibility.ask(pid, { windows.perform(action, on: windowID) }) {
        case .done: break
        case .windowNotFound: return record(Self.windowNotFound(for: action), level: .failure)
        case .buttonMissing: return record(Self.windowButtonMissing(for: action), level: .failure)
        }
        Task { @MainActor [weak self] in
            // The window takes a moment to animate away before the window server stops listing it.
            try? await Task.sleep(for: .milliseconds(400))
            self?.coordinator?.refreshWindowList()
        }
    }

    /// The menu rather than a shortcut: Cmd-N in Zed is a new file. Cmd-N is the fallback for an app with no such item.
    func openNewWindow(bundleIdentifier: String) async {
        guard let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier)
            .first(where: { $0.activationPolicy == .regular })
        else {
            launchApplication(bundleIdentifier: bundleIdentifier)
            return
        }
        let pid = running.processIdentifier
        await bringToFront(running)
        let before = Set(Self.windowIDs(ofProcess: pid))
        Task { @MainActor [weak self] in
            // Keys posted before the application is frontmost go to whatever was.
            try? await Task.sleep(for: .milliseconds(250))
            let windows = ApplicationWindows(pid: pid)
            if await !Accessibility.ask(pid, { windows.pressNewWindowMenuItem() }) {
                Self.postCommandN(to: pid)
            }
            for _ in 0..<10 {
                try? await Task.sleep(for: .milliseconds(200))
                guard let self else { return }
                if let fresh = Self.windowIDs(ofProcess: pid).first(where: { !before.contains($0) }) {
                    self.coordinator?.refreshWindowList()
                    self.applyCaptureSource(.window(fresh))
                    // Once more after it has settled: a window that has just appeared can still
                    // be missing its title and picture on the first pass.
                    try? await Task.sleep(for: .seconds(1))
                    self.coordinator?.refreshWindowList()
                    return
                }
            }
            self?.coordinator?.refreshWindowList()
        }
    }

    private static func postCommandN(to pid: pid_t) {
        let source = CGEventSource(stateID: .hidSystemState)
        let keyN: CGKeyCode = 45
        for down in [true, false] {
            guard let event = CGEvent(keyboardEventSource: source, virtualKey: keyN, keyDown: down)
            else { continue }
            event.flags = .maskCommand
            event.postToPid(pid)
        }
    }

    private static func windowIDs(ofProcess pid: pid_t) -> [CGWindowID] {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
            as? [[String: Any]] ?? []
        return list.compactMap { info in
            guard info[kCGWindowOwnerPID as String] as? pid_t == pid,
                  info[kCGWindowLayer as String] as? Int == 0
            else { return nil }
            return info[kCGWindowNumber as String] as? CGWindowID
        }
    }
}
