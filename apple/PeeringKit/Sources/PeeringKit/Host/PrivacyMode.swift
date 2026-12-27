/// Whether this Mac's displays are hidden from whoever is in the room, and what each ask does about it.
///
/// Pure. The host carries out the effects in the order they come back.
public struct PrivacyMode: Sendable, Equatable {
    public enum Effect: Sendable, Equatable {
        /// Counted as a choice somebody made.
        case countChange
        case watchDisplays
        case stopWatchingDisplays
        /// From here there is something to take back when the phones go.
        case markOn
        /// Dim what takes a brightness write and curtain the rest, from the display list as it is now.
        case cover
        case restoreBrightness
        case liftCurtain
        case sayRestored
    }

    public private(set) var isOn = false
    /// How many displays refused their brightness at the last restore.
    private var displaysStillDimmed = 0

    public init() {}

    /// The watch comes before the cover, so a display that arrives while the cover goes up is not missed.
    public mutating func turnOn() -> [Effect] {
        guard !isOn else { return [] }
        isOn = true
        return [.countChange, .watchDisplays, .markOn, .cover]
    }

    /// `counted` is false where the host turns it off itself, because a session ended: that is not a choice.
    /// Off while off still restores brightness, which repairs a level a run before this one left dimmed, or one that refused last time.
    public mutating func turnOff(counted: Bool) -> [Effect] {
        guard isOn else { return [.restoreBrightness] }
        isOn = false
        return (counted ? [.countChange] : []) + [.stopWatchingDisplays, .restoreBrightness, .liftCurtain, .sayRestored]
    }

    /// The display list changed. The cover is laid again from the new list, so one attached mid-session does not escape.
    public func displaysChanged() -> [Effect] {
        isOn ? [.cover] : []
    }

    /// The host's word after each ``Effect/restoreBrightness``.
    public mutating func brightnessRestored(leavingDimmed count: Int) {
        displaysStillDimmed = count
    }

    /// False while a display is still dark: privacy stays owed and the next ending tries the brightness again.
    public var isTakenBack: Bool {
        !isOn && displaysStillDimmed == 0
    }

    /// The displays a curtain goes on, in the order given: not one that was dimmed, and not one this host made, which has no panel in the room to hide.
    public static func displaysToCurtain(active: [UInt32], dimmed: Set<UInt32>, madeHere: Set<UInt32>) -> [UInt32] {
        active.filter { !dimmed.contains($0) && !madeHere.contains($0) }
    }
}
