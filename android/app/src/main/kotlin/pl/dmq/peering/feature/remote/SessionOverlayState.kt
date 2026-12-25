package pl.dmq.peering.feature.remote

import pl.dmq.peering.session.connection.LatencyQuality
import pl.dmq.peering.session.history.SessionRecord
import pl.dmq.peering.session.path.PathKind

/** What the status pill over the picture says. A null path or latency is not shown. */
data class SessionOverlayState(
    val hostName: String?,
    val latencyMs: Int?,
    val path: SessionRecord.Path?,
    val picture: PictureState,
    val reconnecting: Boolean,
    val quota: QuotaNotice?,
    /** Where a relayed session's picture went since; [path] stays what it was dialled as. */
    val movedPath: PathKind? = null,
) {
    /** Only the poor band speaks: a word that is on screen for most relayed sessions is not a warning. */
    val slowConnection: Boolean
        get() = picture == PictureState.LIVE && !reconnecting && latencyMs != null &&
            LatencyQuality.of(latencyMs.toDouble()) == LatencyQuality.Poor

    companion object {
        fun of(
            hostName: String?,
            latencyMs: Int?,
            path: SessionRecord.Path?,
            picture: PictureState,
            reconnecting: Boolean,
            relayMinutesLeft: Int?,
            movedPath: PathKind? = null,
        ): SessionOverlayState = SessionOverlayState(
            hostName = hostName,
            latencyMs = latencyMs,
            path = path,
            picture = picture,
            reconnecting = reconnecting,
            quota = QuotaNotice.of(path, relayMinutesLeft),
            movedPath = movedPath,
        )
    }
}
