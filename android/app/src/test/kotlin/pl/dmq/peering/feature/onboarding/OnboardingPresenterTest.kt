package pl.dmq.peering.feature.onboarding

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class OnboardingPresenterTest {
    private val store = FakeFirstRunStore()
    private val presenter = OnboardingPresenter(store)

    @Test
    fun theButtonWalksEveryPageAndFinishesFromTheLast() {
        val count = pageCount(endsOnPaywall = false)
        repeat(count) { presenter.advance(count) }
        assertEquals(count - 1, presenter.ui.value.page)
        assertFalse(store.isComplete())

        presenter.advance(count)

        assertTrue(store.isComplete())
        assertTrue(presenter.ui.value.completed)
    }

    @Test
    fun thePaywallIsOnePageMoreForWhoeverHasToBuy() {
        assertEquals(6, pageCount(endsOnPaywall = false))
        assertEquals(7, pageCount(endsOnPaywall = true))
    }

    @Test
    fun backStopsAtTheLanding() {
        presenter.goTo(1)
        assertTrue(presenter.back())
        assertTrue(presenter.back())
        assertEquals(OnboardingPresenter.LANDING, presenter.ui.value.page)
        assertFalse(presenter.back())
    }
}
