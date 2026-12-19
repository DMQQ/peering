package pl.dmq.peering.feature.remote

import pl.dmq.peering.feature.remote.dock.DockApp

/** One button position in the dock: a control, a chord or one of the Mac's apps, and whether it is the first of its group. A slot with none of them is a gap. */
data class DockSlot(val groupId: String, val control: DockControl?, val action: QuickAction?, val startsGroup: Boolean, val app: DockApp? = null)

/** The dock's slots laid onto pages of equal slot counts, and the page each group begins on. */
data class DockPages(val pages: List<List<DockSlot>>, val firstPageOfGroup: Map<String, Int>) {
    fun pageOfApplication(): Int? = firstPageOfGroup.entries.firstOrNull { it.key.startsWith(DockGroups.APP_PREFIX) }?.value
}

object DockPaging {
    const val MAX_PER_PAGE = 5
    const val MIN_PER_PAGE = 3

    /** How many spare controls close the gap a last page would otherwise show, so a dock of any width pages in full rows. */
    fun fillers(columns: Int, fixed: Int, available: Int): Int {
        if (columns <= 0 || fixed < 0) return 0
        val holes = (columns - fixed % columns) % columns
        return minOf(holes, maxOf(0, available))
    }

    /** A phone shows up to this many; a wider dock gains one column per this many dp, as the iPhone and iPad dock does. */
    private const val WIDE_CELL_DP = 60f

    /** Columns for a dock [availableWidthDp] wide: one per [WIDE_CELL_DP] once that passes a phone's five, else what [perPage] gives a narrow phone. */
    fun columns(availableWidthDp: Float, slotMinDp: Float): Int {
        val wide = (availableWidthDp / WIDE_CELL_DP).toInt()
        return if (wide > MAX_PER_PAGE) wide else perPage(availableWidthDp, slotMinDp)
    }

    /** Slots a page of [availableWidthDp] holds when each must be at least [slotMinDp] wide. */
    fun perPage(availableWidthDp: Float, slotMinDp: Float): Int =
        (availableWidthDp / slotMinDp).toInt().coerceIn(MIN_PER_PAGE, MAX_PER_PAGE)

    /**
     * Fills pages in order, [perPage] to a page; a group that begins mid page simply continues where the last one stopped.
     * Only the controls group is padded to full rows (see [fillers]): chords are the person's own, so the last page may show
     * empty cells rather than invented buttons. A group that [DockGroup.fillsPage] is followed by gaps up to the end of its page.
     */
    fun layout(groups: List<DockGroup>, perPage: Int): DockPages {
        val slots = mutableListOf<DockSlot>()
        for (group in groups) {
            val all = group.apps.map { DockSlot(group.id, null, null, false, it) } +
                group.controls.map { DockSlot(group.id, it, null, false) } +
                group.actions.map { DockSlot(group.id, null, it, false) }
            slots += all.mapIndexed { index, slot -> if (index == 0) slot.copy(startsGroup = true) else slot }
            if (group.fillsPage && perPage > 0) repeat((perPage - slots.size % perPage) % perPage) { slots += DockSlot(group.id, null, null, false) }
        }
        val pages = slots.chunked(perPage.coerceAtLeast(1))
        val firstPage = LinkedHashMap<String, Int>()
        pages.forEachIndexed { index, page -> page.filter { it.startsGroup }.forEach { firstPage.putIfAbsent(it.groupId, index) } }
        return DockPages(pages, firstPage)
    }
}
