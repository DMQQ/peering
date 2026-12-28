import CoreFoundation
import Foundation

/// A run loop that Accessibility notifications arrive on, with a thread of its own. An `AXObserver` needs one, and the main one is held up by whatever the window is doing.
/// `@unchecked Sendable`: `loop` never changes, and Core Foundation's run loop calls may be made from any thread.
final class AccessibilityRunLoop: @unchecked Sendable {
    static let textFocus = AccessibilityRunLoop(named: "text-focus")

    let loop: CFRunLoop

    private final class Handover: @unchecked Sendable {
        /// Written before `ready` is signalled and read after it is waited for.
        var loop: CFRunLoop?
        let ready = DispatchSemaphore(value: 0)
    }

    init(named name: String) {
        let handover = Handover()
        let thread = Thread {
            // A run loop with nothing to wait for returns at once.
            RunLoop.current.add(Port(), forMode: .default)
            handover.loop = CFRunLoopGetCurrent()
            handover.ready.signal()
            while true { CFRunLoopRunInMode(.defaultMode, .greatestFiniteMagnitude, false) }
        }
        thread.name = "pl.dmq.peering.host.accessibility.\(name)"
        thread.qualityOfService = .utility
        thread.start()
        handover.ready.wait()
        // Set by the thread before the signal, so the main loop never stands in.
        loop = handover.loop ?? CFRunLoopGetMain()
    }
}
