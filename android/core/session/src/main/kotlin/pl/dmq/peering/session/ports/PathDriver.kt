package pl.dmq.peering.session.ports

/** A change to a path the connection was asked to validate. */
enum class PathChange { VALIDATED, FAILED_VALIDATION, CLOSED }

/** Decides what happens on a connection's paths; the connection calls it on its own thread. */
interface PathDriver {
    fun onPathChange(change: PathChange, peer: PeerAddress, sockets: PathSockets)

    /** Does what is due at [now] (monotonic seconds) and returns how many seconds until it next wants a turn. */
    fun drive(sockets: PathSockets, now: Double): Double
}
