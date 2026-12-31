package pl.dmq.peering.ui.kit

import androidx.compose.runtime.Composable
import androidx.compose.ui.platform.LocalConfiguration

/** A phone on its side: too low to stack what a screen held upright stacks. */
@Composable
fun isShortScreen(): Boolean = LocalConfiguration.current.screenHeightDp < SHORT_SCREEN_DP

private const val SHORT_SCREEN_DP = 500
