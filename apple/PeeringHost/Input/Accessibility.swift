import ApplicationServices

/// The way to another app's accessibility objects. Every call on one is a message that app has to answer, so each is given a limit: a hung app otherwise holds the caller for the system's own, which is seconds.
enum Accessibility {
    private static let timeout: Float = 0.25

    /// Sets the limit for every call this process makes. Set on an app's object it covers that object alone and not the windows and fields read from it; the system-wide object stands for them all.
    static func limitEveryCall() {
        AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), timeout)
    }

    static func application(_ pid: pid_t) -> AXUIElement {
        let element = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(element, timeout)
        return element
    }
}
