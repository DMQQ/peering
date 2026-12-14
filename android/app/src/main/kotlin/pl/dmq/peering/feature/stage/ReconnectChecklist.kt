package pl.dmq.peering.feature.stage

/** The steps a reconnect actually goes through, with the one under way marked, for the card that shows them. */
internal class ReconnectChecklist(stage: ReconnectStage, reached: Reached = Reached.NOTHING_YET) {
    sealed interface Step {
        data object LinkLost : Step
        data object WaitForMac : Step
        data class ReachMac(val overRelay: Boolean?) : Step
        data object Secure : Step
        data object ResumePicture : Step
    }

    enum class State { DONE, CURRENT, PENDING }

    data class Row(val step: Step, val state: State)

    /** How far the connection has got beyond what the stage says: a redial passes through a handshake and a first picture, and a recovered link has done everything. */
    enum class Reached { NOTHING_YET, HANDSHAKE, READY, RECOVERED }

    val rows: List<Row>

    init {
        val current = when (stage) {
            ReconnectStage.WaitingForMac -> Step.WaitForMac
            is ReconnectStage.Redialling -> Step.ReachMac(stage.overRelay)
        }
        val after = buildList {
            if (current is Step.WaitForMac) add(Step.ReachMac(null))
            add(Step.Secure)
            add(Step.ResumePicture)
        }
        val base = listOf(Row(Step.LinkLost, State.DONE), Row(current, State.CURRENT)) + after.map { Row(it, State.PENDING) }
        rows = advanced(base, reached)
    }

    private fun advanced(rows: List<Row>, reached: Reached): List<Row> {
        val current = when (reached) {
            Reached.NOTHING_YET -> return rows
            Reached.RECOVERED -> null
            Reached.HANDSHAKE -> rows.indexOfFirst { it.step == Step.Secure }
            Reached.READY -> rows.indexOfFirst { it.step == Step.ResumePicture }
        }
        val firstCurrent = rows.indexOfFirst { it.state == State.CURRENT }.coerceAtLeast(0)
        return rows.mapIndexed { index, row ->
            when {
                current == null -> row.copy(state = State.DONE)
                // Only a step that comes later can be the one under way; a stall has nothing before the Mac answers.
                index < firstCurrent -> row
                else -> row.copy(state = if (index < current) State.DONE else if (index == current) State.CURRENT else State.PENDING)
            }
        }
    }
}
