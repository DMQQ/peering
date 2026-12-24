package pl.dmq.peering.session.screen.panel

/** Whether an upright screen with nothing else up should be showing the trackpad. */
object TrackpadDue {
    fun isDue(
        landscape: Boolean,
        dismissed: Boolean,
        panelOpen: Boolean,
        keyboardShown: Boolean,
        mosaic: Boolean,
        immersive: Boolean,
        ready: Boolean,
    ): Boolean = ready && !landscape && !dismissed && !panelOpen && !keyboardShown && !mosaic && !immersive
}
