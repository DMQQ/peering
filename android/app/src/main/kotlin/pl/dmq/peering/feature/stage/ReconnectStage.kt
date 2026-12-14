package pl.dmq.peering.feature.stage

/** What a reconnect is doing, which the card words and the checklist follows. */
internal sealed interface ReconnectStage {
    /** The connection is up but the Mac has not answered yet. */
    data object WaitingForMac : ReconnectStage

    /** The session ended and a new one is being dialled. [overRelay] is null while the route is not known. */
    data class Redialling(val attempt: Int, val overRelay: Boolean?) : ReconnectStage
}
