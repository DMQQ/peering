package pl.dmq.peering.feature.connect

import android.content.res.Resources
import pl.dmq.peering.R
import pl.dmq.peering.ui.kit.relativeTime

internal fun MacDetail.text(resources: Resources): String = when (this) {
    is MacDetail.SharedName -> shortId
    // The list is only on screen while the picture is not, so the way back is always worth saying.
    is MacDetail.Open -> resources.getString(
        R.string.mac_tap_to_go_back,
        resources.getString(if (overLan) R.string.mac_connected_lan else R.string.mac_connected_relay),
    )
    MacDetail.Nearby -> resources.getString(R.string.mac_nearby_connect)
    MacDetail.Online -> resources.getString(R.string.mac_online_connect)
    is MacDetail.NotReachable -> lastUsedMillis?.let { usedLine(resources, R.string.mac_not_reachable_used, it) }
        ?: resources.getString(R.string.mac_not_reachable)
    MacDetail.RelayUnavailable -> resources.getString(R.string.mac_relay_unavailable)
    is MacDetail.LastUsed -> usedLine(resources, R.string.mac_last_used, millis)
    MacDetail.WillTryRelay -> resources.getString(R.string.mac_will_try_relay)
    MacDetail.LanOnly -> resources.getString(R.string.mac_lan_only)
}

private fun usedLine(resources: Resources, prefix: Int, millis: Long): String =
    "${resources.getString(prefix).trim()} ${resources.relativeTime(millis)}"
