import ApplicationServices
import AppKit
import Foundation
import RemoteCore
import os

private let frontmostLog = Logger(subsystem: "pl.dmq.peering.host", category: "frontmost")

/// Reports the Mac's frontmost application and its focused window's title, only when either changes.
/// Every mutable property is touched only on `queue`.
nonisolated final class FrontmostAppWatcher: @unchecked Sendable {
    private let queue = DispatchQueue(label: "pl.dmq.peering.host.frontmost-app", qos: .utility)
    private var onChange: (@Sendable (FrontmostApp) -> Void)?
    private var timer: DispatchSourceTimer?
    private var observer: (any NSObjectProtocol)?
    private var last: FrontmostApp?
    private var activationSerial = 0
    private static let pollInterval = DispatchTimeInterval.seconds(1)
    private static let activationSettle = DispatchTimeInterval.milliseconds(250)

    /// Starting again while running sends the current value anyway, for a client that just joined.
    func start(onChange: @escaping @Sendable (FrontmostApp) -> Void) {
        queue.async { [self] in
            self.onChange = onChange
            last = nil
            guard timer == nil else {
                read()
                return
            }
            observer = NSWorkspace.shared.notificationCenter.addObserver(
                forName: NSWorkspace.didActivateApplicationNotification,
                object: nil,
                queue: nil
            ) { @Sendable [weak self] _ in self?.activated() }
            let timer = DispatchSource.makeTimerSource(queue: queue)
            timer.schedule(deadline: .now(), repeating: Self.pollInterval, leeway: .milliseconds(200))
            timer.setEventHandler { [weak self] in self?.read() }
            timer.resume()
            self.timer = timer
        }
    }

    func stop() {
        queue.async { [self] in
            timer?.cancel()
            timer = nil
            if let observer { NSWorkspace.shared.notificationCenter.removeObserver(observer) }
            observer = nil
            onChange = nil
            last = nil
        }
    }

    /// A quick run of activations (Command-Tab held down) settles into one read.
    private func activated() {
        queue.async { [self] in
            activationSerial += 1
            let serial = activationSerial
            queue.asyncAfter(deadline: .now() + Self.activationSettle) { [weak self] in
                guard let self, serial == activationSerial, timer != nil else { return }
                read()
            }
        }
    }

    private func read() {
        guard let app = NSWorkspace.shared.frontmostApplication else { return }
        // Our own window in front is the host's settings, not what the person is working in; querying it over AX can also deadlock SwiftUI (see OwnWindows).
        guard app.processIdentifier != getpid() else { return }
        let current = FrontmostApp(
            name: app.localizedName,
            bundleIdentifier: app.bundleIdentifier,
            windowTitle: Self.focusedWindowTitle(of: app.processIdentifier)
        )
        guard current != last else { return }
        last = current
        frontmostLog.debug("frontmost \(current.bundleIdentifier ?? "unknown", privacy: .public) · \(current.windowTitle ?? "", privacy: .private)")
        onChange?(current)
    }

    private static func focusedWindowTitle(of pid: pid_t) -> String? {
        guard AXIsProcessTrusted() else { return nil }
        let app = AXUIElementCreateApplication(pid)
        // A hung application would otherwise hold the read for the system's default of 6 seconds.
        AXUIElementSetMessagingTimeout(app, 0.25)
        var window: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXFocusedWindowAttribute as CFString, &window) == .success,
              let window, CFGetTypeID(window) == AXUIElementGetTypeID()
        else { return nil }
        var title: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window as! AXUIElement, kAXTitleAttribute as CFString, &title) == .success,
              let title = title as? String, !title.isEmpty
        else { return nil }
        return title
    }
}
