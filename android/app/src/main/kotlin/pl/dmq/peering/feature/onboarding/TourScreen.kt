package pl.dmq.peering.feature.onboarding

import androidx.activity.compose.BackHandler
import androidx.compose.animation.animateColorAsState
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.PagerState
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.launch
import pl.dmq.peering.R
import pl.dmq.peering.feature.paywall.PaywallPresenter
import pl.dmq.peering.feature.paywall.PaywallReason
import pl.dmq.peering.feature.paywall.PaywallScreen
import pl.dmq.peering.ui.kit.Motion
import pl.dmq.peering.ui.kit.QuietButton
import pl.dmq.peering.ui.theme.peeringBackdrop
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PillShape

/** The room the floating button needs, so the pages keep their size when it gives way to the paywall's own. */
private val BUTTON_ROOM = 82.dp

/** The landing, the tour and, for anyone who has to buy, the paywall, as one pager. Its first page is the landing. */
@Composable
internal fun TourScreen(
    presenter: OnboardingPresenter,
    plans: PaywallPresenter,
    pages: TourPages,
    canSkipPaywall: Boolean,
    modifier: Modifier = Modifier,
) {
    val count = pages.count
    val pager = rememberPagerState(initialPage = presenter.ui.value.page + 1) { count + 1 }
    val scope = rememberCoroutineScope()
    val index = pager.currentPage - 1
    fun show(page: Int) {
        scope.launch { pager.animateScrollToPage(page + 1, animationSpec = Motion.spring()) }
    }
    LaunchedEffect(pager) { snapshotFlow { pager.currentPage }.collect { presenter.goTo(it - 1) } }
    BackHandler(enabled = index > OnboardingPresenter.LANDING) { show(index - 1) }
    val onLanding = index == OnboardingPresenter.LANDING
    val onPaywall = pages.isPaywall(index)
    Box(modifier.fillMaxSize().peeringBackdrop()) {
        HorizontalPager(pager, Modifier.fillMaxSize()) { slot ->
            val page = slot - 1
            when {
                page == OnboardingPresenter.LANDING -> LandingPage(isCurrent = onLanding, onContinue = { show(0) })
                pages.isPaywall(page) -> PaywallTourPage(plans, canSkipPaywall, presenter::finish)
                else -> TourPhotoPage(
                    onboardingPages[page],
                    isCurrent = page == index,
                    offset = { pager.offsetOf(slot) },
                    modifier = Modifier.windowInsetsPadding(WindowInsets.navigationBars).padding(bottom = BUTTON_ROOM),
                )
            }
        }
        if (!onLanding) Progress(count, index, Modifier.windowInsetsPadding(WindowInsets.statusBars).padding(horizontal = 22.dp).padding(top = 10.dp))
        if (!onLanding && !onPaywall) {
            OnboardingButton(
                stringResource(if (pages.isLast(index)) R.string.tour_done_button else R.string.tour_next_button),
                onClick = { if (pages.isLast(index)) presenter.advance(count) else show(index + 1) },
                modifier = Modifier.align(Alignment.BottomCenter).windowInsetsPadding(WindowInsets.navigationBars).padding(bottom = 18.dp),
            )
        }
    }
}

private fun PagerState.offsetOf(slot: Int): Float = (slot - currentPage) - currentPageOffsetFraction

/** One bar a step, filled as far as the story has got. */
@Composable
internal fun Progress(count: Int, index: Int, modifier: Modifier) {
    val step = stringResource(R.string.tour_step_of, index + 1, count)
    Row(modifier.clearAndSetSemantics { contentDescription = step }, horizontalArrangement = Arrangement.spacedBy(5.dp)) {
        repeat(count) { number ->
            val tone by animateColorAsState(PeeringColors.ink.copy(alpha = if (number <= index) 0.95f else 0.35f), label = "step")
            Box(Modifier.weight(1f).height(3.dp).clip(PillShape).background(tone))
        }
    }
}

@Composable
private fun PaywallTourPage(plans: PaywallPresenter, canSkip: Boolean, onDone: () -> Unit) {
    Box(Modifier.fillMaxSize()) {
        PaywallScreen(plans, PaywallReason.Trial, onDone, Modifier.windowInsetsPadding(WindowInsets.navigationBars), isTourPage = true)
        // A debug build owes nothing it can pay, so this is the way out without buying.
        if (canSkip) {
            QuietButton(onClick = onDone, modifier = Modifier.align(Alignment.TopEnd).padding(top = 76.dp, end = 12.dp)) {
                androidx.compose.material3.Text("Skip (debug)")
            }
        }
    }
}
