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

    /// A connected client counts as inside the hours: letting go of an assertion under a live session blacks the stream (the display sleeps). The battery rule and a release still win, since both are an explicit choice.
    public func isInForce(hour: Int, clientConnected: Bool, release: KeepAwakeRelease, powerAllowsHolding: Bool) -> Bool {
        withholding(hour: hour, clientConnected: clientConnected, release: release, powerAllowsHolding: powerAllowsHolding) == nil
    }

    /// Nil while the Mac is held. Battery is named first: a release on battery would not hold again on its own anyway, and plugging in is what the user can do.
    public func withholding(hour: Int, clientConnected: Bool, release: KeepAwakeRelease, powerAllowsHolding: Bool) -> KeepAwakeWithholding? {
        if !powerAllowsHolding { return .onBattery }
        switch release {
        case .byUser: return .releasedByUser
        case .hostStopped: return .hostStopped
        case .notReleased: break
        }
        guard isEnabled, !clientConnected, !covers(hour: hour) else { return nil }
        return .outsideHours(resumesAtHour: startHour)
    }
}
