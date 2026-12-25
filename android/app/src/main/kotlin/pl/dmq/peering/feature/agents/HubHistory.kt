package pl.dmq.peering.feature.agents

/** What tapping a history row does: bring a paused chat back, or continue a conversation found on the computer. */
sealed interface HistoryAction {
    data class OpenPaused(val sessionID: String) : HistoryAction

    data class Resume(val resumableID: String, val openElsewhere: Boolean) : HistoryAction
}

/** One past conversation. [dateUnix] is seconds since the Unix epoch. */
data class HistoryEntry(
    val id: String,
    val agentID: String,
    val title: String,
    val detail: String,
    val dateUnix: Long,
    val action: HistoryAction,
)

object HubHistory {
    private const val LIMIT = 25

    /** Paused chats and conversations nobody has open on the computer, newest first. */
    fun entries(ui: HubUi): List<HistoryEntry> {
        val paused = ui.history.map {
            HistoryEntry(
                id = it.id,
                agentID = it.agentID,
                title = it.title,
                detail = folderName(it.directory),
                dateUnix = it.lastActivityUnix,
                action = HistoryAction.OpenPaused(it.id),
            )
        }
        return (paused + ui.resumable.filterNot { it.openElsewhere }.map(::resumableEntry))
            .sortedByDescending { it.dateUnix }
            .take(LIMIT)
    }

    /** Conversations written to a moment ago: a terminal on the computer probably has them open. */
    fun activeOnComputer(ui: HubUi): List<HistoryEntry> =
        ui.resumable.filter { it.openElsewhere }.map(::resumableEntry).sortedByDescending { it.dateUnix }

    private fun resumableEntry(card: ResumableCard) = HistoryEntry(
        id = card.id,
        agentID = card.agentID,
        title = card.title,
        detail = folderName(card.directory),
        dateUnix = card.modifiedAtUnix,
        action = HistoryAction.Resume(card.id, card.openElsewhere),
    )

    /** The search of the history sheet: the title or the folder, case ignored. */
    fun matches(entry: HistoryEntry, query: String): Boolean = query.trim().let {
        it.isEmpty() || entry.title.contains(it, ignoreCase = true) || entry.detail.contains(it, ignoreCase = true)
    }

    private fun folderName(directory: String): String = directory.trimEnd('/').substringAfterLast('/').ifEmpty { directory }
}
