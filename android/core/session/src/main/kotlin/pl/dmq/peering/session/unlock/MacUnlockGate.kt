package pl.dmq.peering.session.unlock

import pl.dmq.peering.wire.NoticeCode
import pl.dmq.peering.wire.NoticePayload

/** Why the password sheet is up: the computer's lock screen, or a window on an unlocked computer asking for the password. */
enum class MacPasswordPurpose { Unlock, Authorize }

/**
 * Decides when the password sheet appears: once per lock, whether the person closes it or not, and again only after the
 * computer has been seen unlocked. A password window the picture cannot show follows the same rule, per prompt.
 * Not thread safe; the screen that owns it calls it from one thread.
 */
class MacUnlockGate {
    private var shownForThisLock = false
    private var shownForThisPrompt = false

    /** Called with every notice the computer sends, null included. True when the sheet should appear now. */
    fun observe(notice: NoticePayload?): Boolean {
        if (!isLocked(notice)) {
            shownForThisLock = false
            return false
        }
        if (shownForThisLock) return false
        shownForThisLock = true
        return true
    }

    /** The same rule for a password window: once per prompt, and again for the next one after the computer has stopped asking. */
    fun observePrompt(notice: NoticePayload?): Boolean {
        if (!isAskingForPassword(notice)) {
            shownForThisPrompt = false
            return false
        }
        if (shownForThisPrompt) return false
        shownForThisPrompt = true
        return true
    }

    /** An explicit ask shows the sheet again even if it was closed, but only while locked: a password typed into an unlocked computer lands in whatever window has focus. */
    fun request(notice: NoticePayload?): Boolean {
        if (!isLocked(notice)) return false
        shownForThisLock = true
        return true
    }

    companion object {
        /** A password window the picture does not show. Only the computer's own notice says so: the phone cannot tell a prompt from any other window. */
        fun isAskingForPassword(notice: NoticePayload?): Boolean = notice?.knownCode == NoticeCode.PromptOutsidePicture

        /** A computer built before notice codes names only the locked display. */
        fun isLocked(notice: NoticePayload?): Boolean =
            notice != null && (notice.knownCode == NoticeCode.ScreenLocked || notice.lockedDisplayID != null)
    }
}
