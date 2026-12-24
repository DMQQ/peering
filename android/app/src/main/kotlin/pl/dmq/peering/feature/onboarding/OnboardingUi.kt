package pl.dmq.peering.feature.onboarding

/** [page] is [OnboardingPresenter.LANDING] or the index of a tour page. */
data class OnboardingUi(
    val page: Int,
    val completed: Boolean,
)
