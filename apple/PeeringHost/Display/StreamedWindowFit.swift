import AppKit
import ApplicationServices
import RemoteCore

/// After the display took a smaller mode: the streamed window or app's windows are brought inside it. macOS shortens a window that is too tall and leaves a wide one as it was, so the stream became a strip.
@MainActor
enum StreamedWindowFit {
    /// Twice, because the system re-places windows for a moment after the switch and undoes the first.
    static func fit(_ source: CaptureSource, onto display: CGDirectDisplayID) {
        guard let pid = processID(of: source), AXIsProcessTrusted() else { return }
        let windows = ApplicationWindows(pid: pid)
        Task { @MainActor in
            for delay in [Duration.milliseconds(300), .milliseconds(900)] {
                try? await Task.sleep(for: delay)
                let usable = usableBounds(of: display)
                await Accessibility.ask(pid) { windows.fit(into: usable, of: CGDisplayBounds(display)) }
            }
        }
    }

    private static func processID(of source: CaptureSource) -> pid_t? {
        switch source {
        case .application(let pid): return pid
        case .window(let id):
            guard let info = (CGWindowListCopyWindowInfo([.optionIncludingWindow], id) as? [[String: Any]])?.first else { return nil }
            return info[kCGWindowOwnerPID as String] as? pid_t
        default: return nil
        }
    }

    /// The display's area without the menu bar and dock, in the top-left coordinates windows use.
    private static func usableBounds(of display: CGDirectDisplayID) -> CGRect {
        let full = CGDisplayBounds(display)
        guard let screen = NSScreen.screens.first(where: {
            ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID) == display
        }) else { return full }
        let primaryHeight = CGDisplayBounds(CGMainDisplayID()).height
        let visible = screen.visibleFrame
        return CGRect(x: visible.minX, y: primaryHeight - visible.maxY, width: visible.width, height: visible.height)
    }
}
