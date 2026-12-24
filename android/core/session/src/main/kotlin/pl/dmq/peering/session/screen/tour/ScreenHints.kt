package pl.dmq.peering.session.screen.tour

import pl.dmq.peering.session.ports.KeyValueStore

/** What the session screen explains once per install: that the picture fits better sideways, then the tour of the screen. */
class ScreenHints(private val store: KeyValueStore) {
    /** A session that comes up sideways marks nothing, so the hint is still owed to the first upright one. */
    var sawLandscapeHint: Boolean
        get() = store.read(HINT) == SEEN
        set(value) = store.write(HINT, if (value) SEEN else "")

    var sawTour: Boolean
        get() = store.read(TOUR) == SEEN
        set(value) = store.write(TOUR, if (value) SEEN else "")

    private companion object {
        const val HINT = "hasSeenLandscapeHint"
        const val TOUR = "hasSeenTourScreen"
        const val SEEN = "1"
    }
}
