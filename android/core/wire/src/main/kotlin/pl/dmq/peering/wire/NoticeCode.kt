package pl.dmq.peering.wire

/** The conditions a host names in [NoticePayload.code], so a phone shows its own wording and keeps the host's sentence as a fallback. */
enum class NoticeCode(val wireName: String) {
    CaptureRecoveryFailed("capture-recovery-failed"),
    ScreenRecordingDenied("screen-recording-denied"),
    ScreenLocked("screen-locked"),
    DisplayDisconnected("display-disconnected"),
    ScreenAsleep("screen-asleep"),
    PromptOutsidePicture("prompt-outside-picture"),
    PrivacyModeFailed("privacy-mode-failed"),
    PrivacyModeUncovered("privacy-mode-uncovered");

    companion object {
        fun of(wireName: String?): NoticeCode? = entries.firstOrNull { it.wireName == wireName }
    }
}
