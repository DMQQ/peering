import Foundation

/// Whether a pointer position reported by the Mac replaces the one this device predicts. A report has no sequence number, so it describes a position some moves ago: adopting it while a hand is still moving snaps the drawn cursor back by every move sent since.
public enum HostPointerAdoption {
    /// Under the Mac's 0.3 s joystick settle delay (`InputInjector.joystickSettleDelay`): the settle report corrects the prediction after a stroke and is never sent again, so a longer window would discard it.
    public static let joystickQuiet: TimeInterval = 0.25

    /// A trackpad swipe ends in a glide and the next swipe often follows at once, so half a second of stillness is what separates a hand on the Mac from the tail of this one.
    public static let trackpadQuiet: TimeInterval = 0.5

    /// `sinceLastMove` is nil when no move was ever sent.
    public static func adopts(isTouched: Bool, sinceLastMove: TimeInterval?, quiet: TimeInterval) -> Bool {
        if isTouched { return false }
        guard let sinceLastMove else { return true }
        return sinceLastMove > quiet
    }
}
