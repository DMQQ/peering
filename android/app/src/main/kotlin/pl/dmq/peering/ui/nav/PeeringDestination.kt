package pl.dmq.peering.ui.nav

import androidx.annotation.StringRes
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Devices
import androidx.compose.material.icons.filled.Dns
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material.icons.outlined.Devices
import androidx.compose.material.icons.outlined.Dns
import androidx.compose.material.icons.outlined.Settings
import androidx.compose.ui.graphics.vector.ImageVector
import pl.dmq.peering.R

/** The root tabs, in the order the iPhone's tabs show them. */
enum class PeeringDestination(
    val route: String,
    @StringRes val labelRes: Int,
    val icon: ImageVector,
    val selectedIcon: ImageVector,
) {
    Connect("connect", R.string.nav_connect, Icons.Outlined.Devices, Icons.Filled.Devices),
    Servers("servers", R.string.nav_servers, Icons.Outlined.Dns, Icons.Filled.Dns),
    Settings("settings", R.string.nav_settings, Icons.Outlined.Settings, Icons.Filled.Settings),
}
