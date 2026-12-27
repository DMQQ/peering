import AppKit
import ApplicationServices
import PeeringKit
import RemoteCore

/// After the display took a smaller mode: the streamed window or app's windows are brought inside it. macOS shortens a window that is too tall and leaves a wide one as it was, so the stream became a strip.
@MainActor
enum StreamedWindowFit {
    /// Twice, because the system re-places windows for a moment after the switch and undoes the first.
    static func fit(_ source: CaptureSource, onto display: CGDirectDisplayID) {
        guard let pid = processID(of: source), AXIsProcessTrusted() else { return }
        Task { @MainActor in
            for delay in [Duration.milliseconds(300), .milliseconds(900)] {
                try? await Task.sleep(for: delay)
                fitWindows(ofProcess: pid, onto: display)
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

    private static func fitWindows(ofProcess pid: pid_t, onto display: CGDirectDisplayID) {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(AXUIElementCreateApplication(pid), kAXWindowsAttribute as CFString, &ref) == .success,
              let windows = ref as? [AXUIElement]
        else { return }
        let bounds = usableBounds(of: display)
        for window in windows {
            guard let frame = HostModel.frame(of: window), CGDisplayBounds(display).intersects(frame),
                  var fitted = WindowFit.fitted(frame, into: bounds)
            else { continue }
            if let size = AXValueCreate(.cgSize, &fitted.size) { AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, size) }
            if let origin = AXValueCreate(.cgPoint, &fitted.origin) { AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, origin) }
        }
    }
}
