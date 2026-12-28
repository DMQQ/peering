/// What a quit's restore of `pmset disablesleep` leaves of this app's claim on the setting.
public enum QuitSleepRestore {
    /// The claim is given up only when the setting is known to stay off: the restore worked, and no change begun before the quit is still running.
    ///
    /// One that outlived the quit's wait can turn the setting on after the restore. With the claim given up the next launch read that as somebody else's setting and never undid it. Kept, the next launch finds the setting on and its own, or off and nothing to own.
    public static func givesUpClaim(restored: Bool, changesDrained: Bool) -> Bool {
        restored && changesDrained
    }
}
