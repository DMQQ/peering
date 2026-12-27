import RemoteCore

/// What the two keep-awake switches come to once the schedule, the battery and a release have had their say (`inForce`).
public enum KeepAwakeHold {
    public static func isHolding(inForce: Bool, keepsAwake: Bool, runsWithLidClosed: Bool) -> Bool {
        inForce && (keepsAwake || runsWithLidClosed)
    }

    /// A switch is on and the Mac is not held, which the pane has to explain.
    public static func isWithheld(inForce: Bool, keepsAwake: Bool, runsWithLidClosed: Bool) -> Bool {
        !inForce && (keepsAwake || runsWithLidClosed)
    }

    /// What the schedule does to `disablesleep` on its clock: the value to set, or nil to run no command.
    /// Only with the rule that makes the command silent, since a password dialog raised on a clock has nobody to answer it. `state` is the cached reading, so a Mac already where it should be costs no subprocess.
    public static func sleepDisabledChange(
        inForce: Bool,
        runsWithLidClosed: Bool,
        ruleInstalled: Bool?,
        state: LidCloseSleep.SleepDisabledState?,
        claimHeld: Bool
    ) -> Bool? {
        guard runsWithLidClosed, ruleInstalled == true else { return nil }
        let target: LidCloseSleep.SleepDisabledState = inForce ? .on : .off
        // Turned off only if this app turned it on: the switch can be on over a setting found on and left as found.
        guard state != target, SleepDisabledClaim.allowsUnasked(disabling: inForce, isHeld: claimHeld) else { return nil }
        return inForce
    }
}
