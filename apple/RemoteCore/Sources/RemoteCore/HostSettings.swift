import Foundation

/// Settings of the Mac host, sent as a patch by a phone and as the full state by the host. In a patch `nil` means leave alone, so a phone changes one thing without knowing the rest.
///
/// Resolution, frame rate and larger text belong to the phone that sent them: the host applies them while that phone streams and goes back to its own stored values when it leaves. The rest are the Mac's, stored on the Mac whoever changes them.
public struct HostSettings: Codable, Sendable, Equatable {
    /// `full`, `threeQuarter` or `half`: the host's own raw values.
    public var captureResolution: String?
    public var captureFrameRate: Int?
    /// `hevc` or `h264`. The Mac's own, not the phone's: the capture pipeline reads it once, so it cannot follow a phone in and out.
    public var captureCodec: String?
    /// How many display modes larger than its own the Mac draws its screen while this phone streams: 0 as it is. See ``LargerTextMode``.
    public var screenScale: Int?
    /// State only: how many such modes the streamed display has, which is where the phone's slider ends. `nil` when there is none to ask.
    public var screenScaleSteps: Int?

    /// The Mac's "Keep Mac awake" switch: an idle-sleep assertion, which needs no permission.
    public var keepMacAwake: Bool?
    public var keepAwakeOnBattery: Bool?
    public var keepAwakeScheduleEnabled: Bool?
    public var keepAwakeStartHour: Int?
    public var keepAwakeEndHour: Int?
    /// State only. The daily wake is set through the system's administrator dialog every time, so it can only be changed at the Mac. `nil` is no daily wake.
    public var wakeScheduleHour: Int?
    public var keepRunningWithLidClosed: Bool?
    /// State only. Turning the lid-close setting on the first time needs an administrator password typed at the Mac, so a phone cannot do it until this is `true`.
    public var lidCloseRuleInstalled: Bool?
    /// An action, not a setting: put the Mac to sleep now. Only ever sent in a patch, never reported back, and not kept by ``applying(_:)``.
    public var sleepNow: Bool?

    public init(
        captureResolution: String? = nil,
        captureFrameRate: Int? = nil,
        captureCodec: String? = nil,
        screenScale: Int? = nil,
        screenScaleSteps: Int? = nil,
        keepMacAwake: Bool? = nil,
        keepAwakeOnBattery: Bool? = nil,
        keepAwakeScheduleEnabled: Bool? = nil,
        keepAwakeStartHour: Int? = nil,
        keepAwakeEndHour: Int? = nil,
        wakeScheduleHour: Int? = nil,
        keepRunningWithLidClosed: Bool? = nil,
        lidCloseRuleInstalled: Bool? = nil,
        sleepNow: Bool? = nil
    ) {
        self.captureResolution = captureResolution
        self.captureFrameRate = captureFrameRate
        self.captureCodec = captureCodec
        self.screenScale = screenScale
        self.screenScaleSteps = screenScaleSteps
        self.keepMacAwake = keepMacAwake
        self.keepAwakeOnBattery = keepAwakeOnBattery
        self.keepAwakeScheduleEnabled = keepAwakeScheduleEnabled
        self.keepAwakeStartHour = keepAwakeStartHour
        self.keepAwakeEndHour = keepAwakeEndHour
        self.wakeScheduleHour = wakeScheduleHour
        self.keepRunningWithLidClosed = keepRunningWithLidClosed
        self.lidCloseRuleInstalled = lidCloseRuleInstalled
        self.sleepNow = sleepNow
    }

    /// Whether the patch carries a stream field, which the host treats as the sender's own for the length of its session.
    public var carriesStreamPreferences: Bool {
        captureResolution != nil || captureFrameRate != nil || screenScale != nil
    }

    /// These settings with a patch laid over them, so a phone can show a change at once and let the host's answer correct it. The lid-close setting is left to that answer: the host may refuse it.
    public func applying(_ patch: HostSettings) -> HostSettings {
        var merged = self
        merged.captureResolution = patch.captureResolution ?? captureResolution
        merged.captureFrameRate = patch.captureFrameRate ?? captureFrameRate
        merged.captureCodec = patch.captureCodec ?? captureCodec
        merged.screenScale = patch.screenScale ?? screenScale
        merged.keepMacAwake = patch.keepMacAwake ?? keepMacAwake
        merged.keepAwakeOnBattery = patch.keepAwakeOnBattery ?? keepAwakeOnBattery
        merged.keepAwakeScheduleEnabled = patch.keepAwakeScheduleEnabled ?? keepAwakeScheduleEnabled
        merged.keepAwakeStartHour = patch.keepAwakeStartHour ?? keepAwakeStartHour
        merged.keepAwakeEndHour = patch.keepAwakeEndHour ?? keepAwakeEndHour
        return merged
    }
}
