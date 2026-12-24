package pl.dmq.peering.session.recovery

/** The steps of a first connection with the one under way marked, in the states of [ReconnectChecklist]. */
class ConnectChecklist(reached: Int) {
    enum class Step { ReachHost, Secure, Picture }

    data class Row(val step: Step, val state: ReconnectChecklist.State)

    /** [reached] counts finished steps: 0 while still reaching the computer, 3 once the picture has arrived. */
    val rows: List<Row> = Step.entries.mapIndexed { index, step ->
        val state = when {
            index < reached -> ReconnectChecklist.State.Done
            index == reached -> ReconnectChecklist.State.Current
            else -> ReconnectChecklist.State.Pending
        }
        Row(step, state)
    }
}
