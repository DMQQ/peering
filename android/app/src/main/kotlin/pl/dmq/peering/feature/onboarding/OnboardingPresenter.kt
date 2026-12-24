package pl.dmq.peering.feature.onboarding

import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update

/**
 * The first run: a landing, the tour's pages, and the paywall as one page more for anyone who has to buy. A flag in
 * [store] is set once it is finished, so a later launch does not show it again.
 */
class OnboardingPresenter(
    private val store: FirstRunStore,
    startAt: Int = LANDING,
) {
    private val model = MutableStateFlow(OnboardingUi(page = startAt, completed = store.isComplete()))
    val ui: StateFlow<OnboardingUi> = model.asStateFlow()

    fun goTo(page: Int) {
        if (model.value.completed) return
        model.update { it.copy(page = page.coerceAtLeast(LANDING)) }
    }

    /** The button under the pages: the next one of [pageCount], or out of the first run from the last. */
    fun advance(pageCount: Int) {
        val current = model.value
        if (current.completed) return
        if (current.page >= pageCount - 1) finish() else goTo(current.page + 1)
    }

    /** One step back. False on the landing, where back leaves the first run's screen. */
    fun back(): Boolean {
        val current = model.value
        if (current.completed || current.page == LANDING) return false
        goTo(current.page - 1)
        return true
    }

    fun finish() {
        if (model.value.completed) return
        store.markComplete()
        model.update { it.copy(completed = true) }
    }

    companion object {
        const val LANDING = -1
    }
}

/** The pages after the landing: the tour, and the paywall when [endsOnPaywall]. */
internal fun pageCount(endsOnPaywall: Boolean): Int = onboardingPages.size + if (endsOnPaywall) 1 else 0
