package pl.dmq.peering.session.agent

/** Which of the chat's three bodies is showing. */
enum class AgentChatPhase {
    LOADING,
    EMPTY,
    CONVERSATION,
    ;

    companion object {
        /** A chat whose history never arrived gives up loading after this long and reads as empty. */
        const val GIVE_UP_MILLIS = 8_000L

        fun of(transcriptIsEmpty: Boolean, isLoaded: Boolean, gaveUpLoading: Boolean): AgentChatPhase = when {
            !transcriptIsEmpty -> CONVERSATION
            !isLoaded && !gaveUpLoading -> LOADING
            else -> EMPTY
        }
    }
}
