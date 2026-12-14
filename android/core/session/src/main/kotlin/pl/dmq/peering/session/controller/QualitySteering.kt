package pl.dmq.peering.session.controller

import pl.dmq.peering.session.connection.SessionCommands
import pl.dmq.peering.session.history.SessionRecord
import pl.dmq.peering.wire.AutoQualityPolicy
import pl.dmq.peering.wire.QualityTier
import pl.dmq.peering.wire.SetStreamQuality

/** Holds the rate the user chose, or runs the policy that moves it, capped at the session's ceiling. */
internal class QualitySteering(private val path: SessionRecord.Path, private val commands: SessionCommands) {
    private var automatic: AutoQualityPolicy? = null
    private var fpsCapped = false

    /** While [powerSaving] the frame rate is capped as well, and once it ends the cap is lifted, since the computer keeps the last one it was given. */
    fun apply(choice: QualityChoice, ceiling: QualityTier, powerSaving: Boolean) {
        val fps = PowerSaving.framesPerSecond(powerSaving, wasCapped = fpsCapped)
        fpsCapped = powerSaving
        when (choice) {
            QualityChoice.Automatic -> {
                val policy = AutoQualityPolicy(path.qualityPath(), ceiling)
                automatic = policy
                commands.offer(SetStreamQuality(fps = fps, bitrateKbps = policy.tier.kbps))
            }
            is QualityChoice.Fixed -> {
                automatic = null
                commands.offer(SetStreamQuality(fps = fps, bitrateKbps = minOf(choice.tier, ceiling).kbps))
            }
        }
    }

    /** The policy reads latency only: the decoder's dropped-frame count is not carried to this layer. */
    fun steer(latencyMillis: Double?) {
        val policy = automatic ?: return
        val latency = latencyMillis ?: return
        val tier = policy.observe(latency, newDroppedFrames = 0) ?: return
        commands.offer(SetStreamQuality(fps = 0, bitrateKbps = tier.kbps))
    }

    private fun SessionRecord.Path.qualityPath(): AutoQualityPolicy.Path = when (this) {
        SessionRecord.Path.LAN -> AutoQualityPolicy.Path.LAN
        SessionRecord.Path.RELAY -> AutoQualityPolicy.Path.RELAY
        SessionRecord.Path.DIRECT -> AutoQualityPolicy.Path.DIRECT
    }
}
