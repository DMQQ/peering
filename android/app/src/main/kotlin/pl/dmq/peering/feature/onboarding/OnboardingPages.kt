package pl.dmq.peering.feature.onboarding

import androidx.annotation.DrawableRes
import androidx.annotation.RawRes
import androidx.annotation.StringRes
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Autorenew
import androidx.compose.material.icons.outlined.CellTower
import androidx.compose.material.icons.outlined.Lan
import androidx.compose.material.icons.outlined.Lock
import androidx.compose.material.icons.outlined.NotificationsActive
import androidx.compose.material.icons.outlined.Numbers
import androidx.compose.material.icons.outlined.PersonOff
import androidx.compose.material.icons.outlined.SwapHoriz
import androidx.compose.material.icons.outlined.TabletAndroid
import androidx.compose.material.icons.outlined.Terminal
import androidx.compose.material.icons.outlined.TouchApp
import androidx.compose.material.icons.outlined.Wifi
import androidx.compose.ui.graphics.vector.ImageVector
import pl.dmq.peering.R

internal const val DOWNLOAD_URL = "https://getpeering.app/download"

/** Something the app does, afloat on a step's photograph. */
internal data class Chip(val icon: ImageVector, @StringRes val text: Int)

/** One screen of the first-run story: a photograph and the few words that go with it (OnboardingStep.swift). */
internal data class OnboardingPage(
    @DrawableRes val photo: Int,
    @StringRes val title: Int,
    @StringRes val body: Int,
    /** A clip that plays over the photograph, whose first frame the photograph is. */
    @RawRes val clip: Int? = null,
    val chips: List<Chip> = emptyList(),
    val offersMacDownload: Boolean = false,
)

internal val onboardingPages: List<OnboardingPage> = listOf(
    OnboardingPage(
        R.drawable.onboarding_couch, R.string.tour_p0_title, R.string.tour_p0_body,
        chips = listOf(
            Chip(Icons.Outlined.Wifi, R.string.tour_p0_chip1),
            Chip(Icons.Outlined.SwapHoriz, R.string.tour_p0_chip2),
            Chip(Icons.Outlined.Lan, R.string.tour_p0_chip3),
            Chip(Icons.Outlined.CellTower, R.string.tour_p0_chip4),
        ),
    ),
    OnboardingPage(
        R.drawable.onboarding_clip_desk, R.string.tour_p1_title, R.string.tour_p1_body, R.raw.step_desk,
        listOf(Chip(Icons.Outlined.TouchApp, R.string.tour_p1_chip1), Chip(Icons.Outlined.TabletAndroid, R.string.tour_p1_chip2)),
    ),
    OnboardingPage(
        R.drawable.onboarding_clip_agents, R.string.tour_p2_title, R.string.tour_p2_body, R.raw.step_agents,
        listOf(Chip(Icons.Outlined.Terminal, R.string.tour_p2_chip1), Chip(Icons.Outlined.NotificationsActive, R.string.tour_p2_chip2)),
    ),
    OnboardingPage(
        R.drawable.onboarding_clip_unlock, R.string.tour_p3_title, R.string.tour_p3_body, R.raw.step_unlock,
        listOf(Chip(Icons.Outlined.Lock, R.string.tour_p3_chip1), Chip(Icons.Outlined.PersonOff, R.string.tour_p3_chip2)),
    ),
    OnboardingPage(
        R.drawable.onboarding_travel, R.string.tour_p4_title, R.string.tour_p4_body,
        chips = listOf(Chip(Icons.Outlined.Numbers, R.string.tour_p4_chip1), Chip(Icons.Outlined.Autorenew, R.string.tour_p4_chip2)),
    ),
    OnboardingPage(R.drawable.onboarding_mac, R.string.tour_p5_title, R.string.tour_p5_body, offersMacDownload = true),
)
