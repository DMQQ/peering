package pl.dmq.peering.feature.share

import pl.dmq.peering.session.controller.SessionPhase

/** What the screen that asks where shared files go can offer, from where the share has got to. */
internal enum class SendStage {
    /** Nothing shared is waiting. */
    NONE,

    /** Files wait, but no computer is connected to say where they go. */
    WAITING_FOR_COMPUTER,

    /** The last used computer is being dialled for the share. */
    CONNECTING,

    /** That dial ended without a session. */
    CONNECT_FAILED,

    /** A computer is connected and its folders can be browsed. */
    CHOOSING,
    ;

    companion object {
        fun of(
            waiting: Int,
            computerReady: Boolean,
            canBrowseFiles: Boolean,
            dialling: Boolean = false,
            dialFailed: Boolean = false,
        ): SendStage = when {
            waiting == 0 -> NONE
            computerReady && canBrowseFiles -> CHOOSING
            dialFailed -> CONNECT_FAILED
            dialling -> CONNECTING
            else -> WAITING_FOR_COMPUTER
        }
    }
}

/** The one button under the folders. */
internal enum class SendAction {
    /** No folder is on screen yet. */
    UNAVAILABLE,

    /** The documents are still being copied. */
    PREPARING,
    SEND,
    SENDING,
    DONE,
    ;

    val isAvailable: Boolean get() = this == SEND || this == DONE

    companion object {
        fun of(started: Boolean, uploading: Boolean, hasFolder: Boolean, preparing: Boolean = false): SendAction = when {
            started && uploading -> SENDING
            started -> DONE
            preparing -> PREPARING
            hasFolder -> SEND
            else -> UNAVAILABLE
        }
    }
}

/** Whether the dial a share started is under way or over, read from the session it opened. */
internal object SharePhase {
    /** Started by the share and the session neither ready nor given up. */
    fun dialling(dialledHost: String?, phase: SessionPhase?): Boolean =
        dialledHost != null && phase !is SessionPhase.Ready && !isOver(phase)

    fun dialFailed(dialledHost: String?, phase: SessionPhase?): Boolean = dialledHost != null && isOver(phase)

    private fun isOver(phase: SessionPhase?): Boolean = phase is SessionPhase.Failed || phase == SessionPhase.Ended
}
