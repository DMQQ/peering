import Foundation

/// The record that this app turned `pmset disablesleep` on. The setting outlives the process and names no owner, so this is how the schedule, quit and the next launch undo only this app's own work.
public struct SleepDisabledClaim {
    static let key = "sleepDisabledByThisApp"

    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public var isHeld: Bool { defaults.bool(forKey: Self.key) }

    /// Before the command. Turning the setting on is claimed first: claimed after, a crash in between left a Mac that would not sleep and a next launch that took the setting for somebody else's. Returns what was held, for ``finish(disabling:succeeded:heldBefore:)``.
    public func begin(disabling: Bool) -> Bool {
        let heldBefore = isHeld
        if disabling { defaults.set(true, forKey: Self.key) }
        return heldBefore
    }

    public func finish(disabling: Bool, succeeded: Bool, heldBefore: Bool) {
        defaults.set(Self.isHeldAfter(disabling: disabling, succeeded: succeeded, heldBefore: heldBefore), forKey: Self.key)
    }

    /// The setting was found off, or turned off by a root script: nothing is left to own.
    public func drop() {
        defaults.set(false, forKey: Self.key)
    }

    /// Given up only once the setting is known to be off again; a command that failed leaves the claim as it was.
    public static func isHeldAfter(disabling: Bool, succeeded: Bool, heldBefore: Bool) -> Bool {
        succeeded ? disabling : heldBefore
    }

    /// What the app may do with nobody asking (the schedule, the battery floor, quit, a launch): turn the setting on, and turn off only what it turned on. A setting somebody else left on is never undone that way.
    public static func allowsUnasked(disabling: Bool, isHeld: Bool) -> Bool {
        disabling || isHeld
    }
}
