package pl.dmq.peering.session.controller

import pl.dmq.peering.session.ports.Clock
import pl.dmq.peering.session.video.VideoConfigWatch

/** Asks the host to describe the stream again when a ready link never got a description, and says how the link ends when asking did not help. */
internal class DescriptionAsk(
    private val clock: Clock,
    private val mark: (String) -> Unit,
    private val askAgain: () -> Unit,
) {
    private val watch = VideoConfigWatch()

    /** How the link should end, or null to carry on. A lane that never opened is the lane's own failure, so a link with one is never ended here. */
    fun tick(hasDescription: Boolean, picturesArrive: Boolean, applies: Boolean, hasLane: Boolean): LinkEnd? {
        when (watch.advance(clock.monotonicSeconds(), hasDescription, picturesArrive, applies)) {
            VideoConfigWatch.Step.Wait -> Unit
            VideoConfigWatch.Step.Ask -> {
                mark("no stream description since the session became ready, asking the computer to send the picture again")
                askAgain()
            }
            VideoConfigWatch.Step.Redial -> if (!hasLane) {
                mark("the computer never described the stream after being asked, replacing the connection")
                return LinkEnd.Lost(LostLink.NoPicture)
            }
            VideoConfigWatch.Step.GiveUp -> if (!hasLane) {
                mark("the computer answered all along and never began its stream, ending the session")
                return LinkEnd.Terminal(SessionFailure.PictureNeverStarted)
            }
        }
        return null
    }
}
