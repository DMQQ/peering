package pl.dmq.peering.session.screen.notice

import pl.dmq.peering.wire.CaptureSource
import pl.dmq.peering.wire.NoticeCode
import pl.dmq.peering.wire.NoticePayload

enum class HostNoticeButton { UNLOCK, ENTER_PASSWORD, SHOW_WHOLE_SCREEN }

/** Whether the locked display is the one on the phone, which says what the person has to do next. */
enum class LockHint { TAP_UNLOCK, ELSEWHERE }

/** What the layer over the picture says about a condition on the computer, and what it offers to do. */
data class HostNoticeLayer(
    val code: NoticeCode?,
    val message: String,
    val symbol: String?,
    val hint: LockHint?,
    val buttons: List<HostNoticeButton>,
    /** The display the buttons act on. */
    val displayId: Long?,
) {
    companion object {
        /** Null when there is nothing to say, or the password is being typed: the sheet up, or the keyboard on the lock screen. */
        fun of(notice: NoticePayload?, viewed: CaptureSource?, keyboardShown: Boolean, sheetUp: Boolean): HostNoticeLayer? {
            val message = notice?.message ?: return null
            val locked = notice.lockedDisplayID
            val viewsLocked = locked != null && viewed == CaptureSource.Display(locked)
            if (sheetUp || (keyboardShown && viewsLocked)) return null
            val prompt = notice.promptDisplayID
            return HostNoticeLayer(
                code = notice.knownCode,
                message = message,
                symbol = notice.symbol,
                hint = locked?.let { if (viewsLocked) LockHint.TAP_UNLOCK else LockHint.ELSEWHERE },
                buttons = when {
                    locked != null -> listOf(HostNoticeButton.UNLOCK)
                    prompt != null -> listOf(HostNoticeButton.ENTER_PASSWORD, HostNoticeButton.SHOW_WHOLE_SCREEN)
                    else -> emptyList()
                },
                displayId = locked ?: prompt,
            )
        }
    }
}
