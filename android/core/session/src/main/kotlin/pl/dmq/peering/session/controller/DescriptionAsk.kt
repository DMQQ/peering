package pl.dmq.peering.session.controller

import pl.dmq.peering.session.ports.Clock
import pl.dmq.peering.session.video.VideoConfigWatch

/** Asks the host to describe the stream again when a ready link never got a description, and gives up on the link when asking did not help. */
internal class DescriptionAsk(
    private val clock: Clock,
    private val readyAtSeconds: Double,
    private val mark: (String) -> Unit,
    private val askAgain: () -> Unit,
) {
    private val watch = VideoConfigWatch()

    /** True when the link should be replaced. A lane that never opened is the lane's own failure, so a link with one is never replaced here. */
    fun tick(hasDescription: Boolean, applies: Boolean, hasLane: Boolean): Boolean {
        when (watch.advance(clock.monotonicSeconds(), readyAtSeconds, hasDescription, applies)) {
            VideoConfigWatch.Step.Wait -> Unit
            VideoConfigWatch.Step.Ask -> {
                mark("no stream description since the session became ready, asking the computer to send the picture again")
                askAgain()
            }
            VideoConfigWatch.Step.Redial -> if (!hasLane) {
                mark("the computer never described the stream after being asked, replacing the connection")
                return true
            }
        }
        return false
    }
}
