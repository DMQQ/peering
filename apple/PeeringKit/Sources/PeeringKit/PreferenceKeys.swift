import Foundation

public enum PreferenceKeys {
    /// The joystick's orbit folded to its single app key by a swipe toward the stick.
    public static let foldsJoystickOrbit = "Peering.foldsJoystickOrbit"
    public static let hidesPanelAfterSelect = "Peering.hidesPanelAfterSelect"
    public static let pipAutoStart = "Peering.pipAutoStart"
    /// The round trip in the session pill. Off by default: a number there reads as a warning even at 90 ms.
    public static let showsPingInPill = "Peering.showsPingInPill"
    /// The picture's frame rate and received bitrate in the session pill. Off by default, for diagnosing.
    public static let showsVideoStatsInPill = "Peering.showsVideoStatsInPill"
    public static let opensKeyboardForTextFields = "Peering.opensKeyboardForTextFields"
    /// Zoom the picture to the Mac's text caret while typing, and keep it in view. On by default.
    public static let zoomsToTextFields = "Peering.zoomsToTextFields"
    /// Shortcuts picked for the Mac's frontmost app, by the on-device model where there is one. On by default.
    public static let suggestsActions = "Peering.suggestsActions"
    /// Set by both finishing and skipping the tour.
    public static let hasSeenWelcome = "Peering.hasSeenWelcome"
    /// Set when the first-connection guide is finished or skipped; it is also never shown once a Mac is paired. See `FirstConnectionScreen`.
    public static let hasDismissedFirstConnection = "Peering.hasDismissedFirstConnection"
    /// The id of the last release the What's New sheet was shown for; see ``WhatsNewPolicy``.
    public static let lastSeenWhatsNew = "Peering.lastSeenWhatsNew"
    /// Set when the card appears, not when dismissed: the remote screen is rebuilt each session, so a flag written only by the tap would let it return.
    public static let hasSeenLandscapeHint = "Peering.hasSeenLandscapeHint"
    /// Anonymous usage counts; on unless the user turns it off. See `Analytics`.
    public static let analyticsEnabled = "Peering.analyticsEnabled"
    public static let allowRelay = "Peering.allowRelay"
    public static let requireBiometricUnlock = "Peering.requireBiometricUnlock"
    public static let hostAudioMuted = "Peering.hostAudioMuted"
    public static let liveActivities = "Peering.liveActivities"
    /// "Notify me only for decisions": the Mac pushes approvals and questions, not finished turns. Told to each Mac on connect.
    public static let agentDecisionsOnly = "Peering.agentDecisionsOnly"
    public static let keyboardMode = "Peering.keyboardMode"
    /// Settings is unreachable while connected, so this is a preference and never a command; see ``SessionModel/applyInitialQuality()``.
    public static let streamQuality = "Peering.streamQuality"
    /// A flag rather than `sessionHistory.count == 1`: the history prunes to twenty-five records.
    public static let offeredAfterFirstSession = "Peering.offeredAfterFirstSession"
    /// A JSON ``ReviewPromptPolicy/Tally``: sessions worth counting, when the first was, and when the system was last asked to show the rating prompt.
    public static let reviewPromptTally = "Peering.reviewPromptTally"
    public static let relayRemainingReport = "Peering.relayRemainingReport"
    /// The relay's day bucket (epoch seconds divided into days, see `Relay/src/quota.rs`), not a moment.
    public static let lowRelayOfferWindow = "Peering.lowRelayOfferWindow"
    /// Persisted so observe mode's no-input promise survives a relaunch.
    public static let interactionMode = "Peering.interactionMode"
    /// On: the mode picker shows on every connect instead of opening the mode last chosen for that Mac.
    public static let asksSessionModeOnConnect = "Peering.asksSessionModeOnConnect"
    /// Set once the dock has shown, by a short nudge, that it scrolls sideways.
    public static let dockNudgeShown = "Peering.dockNudgeShown"
    public static let scalesToFill = "Peering.scalesToFill"
    /// Whether the keyboard bar shows its shortcut keys. Off by default: most typing needs only the field, which is then larger.
    public static let pointerSpeed = "Peering.pointerSpeed"
    /// Which pointer control portrait shows: a trackpad or the joystick. Landscape always shows the joystick.
    public static let pointerControl = "Peering.pointerControl"
    /// What this phone asks of a Mac's capture: unset until chosen. See ``PhoneStreamChoices``.
    public static let macCaptureResolution = "Peering.macCaptureResolution"
    public static let macCaptureFrameRate = "Peering.macCaptureFrameRate"
    public static let macScreenScale = "Peering.macScreenScale"
    public static let terminalHistory = "Peering.terminalHistory"
    public static let terminalTextSize = "Peering.terminalTextSize"
    public static let customMacros = "Peering.customMacros"
    /// A JSON array of host IDs that were never told to forget this phone's push token. See ``PushForgetDebt``.
    public static let pendingPushForgets = "Peering.pendingPushForgets"

    // One flag per tour; read and written through ``Tour``.
    public static let hasSeenTourConnect = "Peering.hasSeenTourConnect"
    public static let hasSeenTourServers = "Peering.hasSeenTourServers"
    public static let hasSeenTourShell = "Peering.hasSeenTourShell"
    public static let hasSeenTourTerminal = "Peering.hasSeenTourTerminal"
    public static let hasSeenTourScreen = "Peering.hasSeenTourScreen"
}
