package pl.dmq.peering.session.screen.shortcuts

/** A modifier works both ways a Mac's does: tapped it latches, held while another finger presses keys it lets go with the finger. */
object ModifierHoldRule {
    fun releasesOnLift(wasLatchedAtPress: Boolean, keysPressedWhileHeld: Boolean): Boolean =
        wasLatchedAtPress != keysPressedWhileHeld
}
