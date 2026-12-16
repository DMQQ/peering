package pl.dmq.peering.feature.agents

import pl.dmq.peering.session.agent.AgentTabOrder

/** Where one card of the switcher grid is drawn, in one shared coordinate space. */
data class CellBounds(val left: Float, val top: Float, val right: Float, val bottom: Float) {
    fun contains(x: Float, y: Float): Boolean = x >= left && x < right && y >= top && y < bottom
}

/**
 * Decides the new order while a card is dragged over the grid: the dragged card takes the place of the card under the
 * finger. Cards slide to their new places, so the bounds read just after a move can still be the old ones; the card
 * just swapped with is ignored until the finger has been over a different card or none, which stops a swap from undoing itself.
 */
class SwitcherReorder {
    private var justSwappedWith: String? = null

    /** The order after the finger reaches ([x], [y]), or null when nothing moves. */
    fun hover(ids: List<String>, dragged: String, x: Float, y: Float, cells: Map<String, CellBounds>): List<String>? {
        val over = cells.entries.firstOrNull { (id, bounds) -> id != dragged && id in ids && bounds.contains(x, y) }?.key
        if (over != justSwappedWith) justSwappedWith = null
        if (over == null || over == justSwappedWith) return null
        justSwappedWith = over
        val next = AgentTabOrder.moving(dragged, over, ids)
        return next.takeIf { it != ids }
    }

    fun reset() {
        justSwappedWith = null
    }
}
