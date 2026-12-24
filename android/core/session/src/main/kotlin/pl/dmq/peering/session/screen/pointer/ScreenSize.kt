package pl.dmq.peering.session.screen.pointer

data class ScreenSize(val width: Double, val height: Double) {
    companion object {
        val ZERO = ScreenSize(0.0, 0.0)
    }
}
