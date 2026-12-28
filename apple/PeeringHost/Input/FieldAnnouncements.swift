import ApplicationServices
import Foundation
import PeeringKit

/// What the app with the keyboard says about its focus, its window and the field typed into.
/// `@unchecked Sendable`: every mutable property is touched only on the text focus watcher's queue.
final class FieldAnnouncements: @unchecked Sendable {
    /// What a notification's callback is handed instead of an object that could go: it is kept for good, since a notification can be on its way while its observer is taken down.
    private final class Relay: Sendable {
        let tell: @Sendable (FieldReadPace.Announcement) -> Void

        init(tell: @escaping @Sendable (FieldReadPace.Announcement) -> Void) {
            self.tell = tell
        }
    }

    private static let ofTheApp = [
        kAXFocusedUIElementChangedNotification, kAXFocusedWindowChangedNotification,
        kAXWindowMovedNotification, kAXWindowResizedNotification,
    ]
    private static let ofTheField = [kAXValueChangedNotification, kAXSelectedTextChangedNotification]

    private let relay: UnsafeMutableRawPointer
    private var observer: AXObserver?
    private var process: pid_t?
    private var field: AXUIElement?

    /// - Parameter tell: called on the Accessibility thread.
    init(tell: @escaping @Sendable (FieldReadPace.Announcement) -> Void) {
        relay = Unmanaged.passRetained(Relay(tell: tell)).toOpaque()
    }

    /// Listens to one app at a time. Asked again for the same one it does nothing, unless that app was too busy to be asked.
    func follow(process pid: pid_t) {
        guard pid != process else { return }
        stop()
        process = pid
        // Our own windows would answer on this thread. See ``OwnWindows``.
        guard pid != getpid() else { return }
        var created: AXObserver?
        guard AXObserverCreate(pid, Self.received, &created) == .success, let created else { return }
        let app = Accessibility.application(pid)
        for name in Self.ofTheApp where AXObserverAddNotification(created, app, name as CFString, relay) == .cannotComplete {
            process = nil
            return
        }
        CFRunLoopAddSource(AccessibilityRunLoop.textFocus.loop, AXObserverGetRunLoopSource(created), .defaultMode)
        observer = created
    }

    /// Whether the app agreed to say when this field changes. That it does is another matter: see ``FieldReadPace``.
    func follow(field element: AXUIElement, of pid: pid_t) -> Bool {
        follow(process: pid)
        guard let observer else { return false }
        dropField()
        field = element
        // Both are asked for: an app can take the one and refuse the other.
        let answers = Self.ofTheField.map { AXObserverAddNotification(observer, element, $0 as CFString, relay) }
        return answers.contains(.success)
    }

    func stop() {
        dropField()
        if let observer {
            CFRunLoopRemoveSource(AccessibilityRunLoop.textFocus.loop, AXObserverGetRunLoopSource(observer), .defaultMode)
        }
        observer = nil
        process = nil
    }

    private func dropField() {
        if let observer, let field {
            for name in Self.ofTheField { AXObserverRemoveNotification(observer, field, name as CFString) }
        }
        field = nil
    }

    /// Explicitly `@Sendable`: an inferred main actor isolation traps in a C callback.
    private static let received: AXObserverCallback = { @Sendable _, _, notification, refcon in
        guard let refcon else { return }
        let relay = Unmanaged<Relay>.fromOpaque(refcon).takeUnretainedValue()
        switch notification as String {
        case kAXFocusedUIElementChangedNotification, kAXFocusedWindowChangedNotification: relay.tell(.focus)
        case kAXWindowMovedNotification, kAXWindowResizedNotification: relay.tell(.layout)
        default: relay.tell(.contents)
        }
    }
}
