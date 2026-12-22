import Foundation

/// Whether a pointer position reported by the Mac replaces this device's. The phone's position wins: once it has moved the pointer, only the report that echoes its own stroke is taken, never a hand on the Mac.
public enum HostPointerAdoption {
    /// Under the Mac's 0.3 s joystick settle delay (`InputInjector.joystickSettleDelay`): the settle report corrects the prediction after a stroke and is never sent again, so a longer window would discard it.
    public static let joystickQuiet: TimeInterval = 0.25

    /// A trackpad swipe ends in a glide and the next swipe often follows at once, so reports inside half a second are the tail of this one.
    public static let trackpadQuiet: TimeInterval = 0.5

    /// The Mac's settle report for a stroke arrives 0.3 s after it plus the round trip; anything later is the Mac's own mouse.
    public static let echoWindow: TimeInterval = 1.2

    /// `sinceLastMove` is nil when this device has never placed the pointer, which is when the Mac's answer is all there is.
    public static func adopts(isTouched: Bool, sinceLastMove: TimeInterval?, quiet: TimeInterval) -> Bool {
        if isTouched { return false }
        guard let sinceLastMove else { return true }
        return sinceLastMove > quiet && sinceLastMove < echoWindow
    }
}
