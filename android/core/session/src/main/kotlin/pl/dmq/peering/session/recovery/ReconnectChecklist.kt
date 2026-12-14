package pl.dmq.peering.session.recovery

import pl.dmq.peering.session.recovery.LinkRecoveryIndicator.Stage

/** The steps a reconnect actually goes through, with the one under way marked, for the card that shows them. */
class ReconnectChecklist(stage: Stage, reached: Reached = Reached.NothingYet) {
    sealed interface Step {
        data object LinkLost : Step

        data object MoveToRelay : Step

        data object WaitForHost : Step

        data class ReachHost(val overRelay: Boolean?) : Step

        data object Secure : Step

        data object ResumePicture : Step
    }

    enum class State { Done, Current, Pending }

    data class Row(val step: Step, val state: State)

    /** How far the connection has got, beyond what the stage says: a redial passes through a handshake and a first picture, and a recovered link has done everything. */
    enum class Reached { NothingYet, Handshake, Ready, Recovered }

    val rows: List<Row>

    init {
        val current: Step = when (stage) {
            Stage.MovingToRelay -> Step.MoveToRelay
            Stage.WaitingForHost -> Step.WaitForHost
            is Stage.Redialling -> Step.ReachHost(stage.overRelay)
        }
        val after = buildList {
            if (current == Step.MoveToRelay) add(Step.ReachHost(overRelay = true))
            if (current == Step.WaitForHost) add(Step.ReachHost(overRelay = null))
            add(Step.Secure)
            add(Step.ResumePicture)
        }
        val initial = listOf(Row(Step.LinkLost, State.Done), Row(current, State.Current)) + after.map { Row(it, State.Pending) }
        rows = advanced(initial, reached)
    }

    private fun advanced(rows: List<Row>, reached: Reached): List<Row> {
        val current: Int? = when (reached) {
            Reached.NothingYet -> return rows
            Reached.Recovered -> null
            Reached.Handshake -> rows.indexOfFirst { it.step == Step.Secure }
            Reached.Ready -> rows.indexOfFirst { it.step == Step.ResumePicture }
        }
        val firstCurrent = rows.indexOfFirst { it.state == State.Current }.coerceAtLeast(0)
        return rows.mapIndexed { index, row ->
            when {
                current == null -> Row(row.step, State.Done)
                // Only a step that comes later can be the one under way; a stall has nothing before the host answers.
                index < firstCurrent -> row
                else -> Row(row.step, if (index < current) State.Done else if (index == current) State.Current else State.Pending)
            }
        }
    }
}
