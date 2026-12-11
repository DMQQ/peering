/// Whether the keep-awake switches hold the Mac awake right now.
public struct KeepAwakeSchedule: Equatable, Sendable {
    public var isEnabled: Bool
    public var startHour: Int
    public var endHour: Int

    public init(isEnabled: Bool, startHour: Int, endHour: Int) {
        self.isEnabled = isEnabled
        self.startHour = startHour
        self.endHour = endHour
    }

    /// An end before a start crosses midnight; equal hours cover the whole day.
    public func covers(hour: Int) -> Bool {
        if startHour == endHour { return true }
        if startHour < endHour { return hour >= startHour && hour < endHour }
        return hour >= startHour || hour < endHour
    }

    /// A connected client counts as inside the hours: letting go of an assertion under a live session blacks the stream (the display sleeps). The battery rule and a release by hand still win, since both are the user's explicit choice.
    public func isInForce(hour: Int, clientConnected: Bool, releasedByHand: Bool, powerAllowsHolding: Bool) -> Bool {
        if releasedByHand || !powerAllowsHolding { return false }
        guard isEnabled else { return true }
        return clientConnected || covers(hour: hour)
    }
}
