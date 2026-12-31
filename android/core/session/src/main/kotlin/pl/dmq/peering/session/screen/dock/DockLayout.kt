package pl.dmq.peering.session.screen.dock

import kotlinx.serialization.Serializable
import pl.dmq.peering.wire.Modifiers
import java.util.UUID

/** What the person put in the dock, in what order. Ids this layout has never heard of keep their default place at the end. */
@Serializable
data class DockLayout(
    val order: List<String> = emptyList(),
    val hidden: Set<String> = emptySet(),
    val shortcuts: List<Shortcut> = emptyList(),
    /** Keyed by host; a host with no pins has no entry. */
    val pinned: Map<String, List<PinnedApp>> = emptyMap(),
    val showsAppActions: Boolean = true,
) {
    @Serializable
    data class Shortcut(val id: String, val label: String, val keyCode: Int, val modifiers: Modifiers)

    @Serializable
    data class PinnedApp(val bundleIdentifier: String, val title: String)

    /** Every button that can be placed, in the person's order. */
    fun ordered(builtIn: List<String>): List<String> {
        val all = builtIn + shortcuts.map { it.id }
        val known = order.filter(all::contains)
        return known + all.filterNot(known::contains)
    }

    /** The buttons the dock draws. */
    fun arranged(builtIn: List<String>): List<String> = ordered(builtIn).filterNot(hidden::contains)

    fun reordered(ids: List<String>): DockLayout = copy(order = ids)

    fun withShown(isShown: Boolean, id: String): DockLayout = copy(hidden = if (isShown) hidden - id else hidden + id)

    /** The new layout and the id the shortcut was given. */
    fun adding(label: String, keyCode: Int, modifiers: Modifiers): Pair<DockLayout, String> {
        val id = "custom:${UUID.randomUUID()}"
        return copy(shortcuts = shortcuts + Shortcut(id, label, keyCode, modifiers)) to id
    }

    fun shortcut(id: String): Shortcut? = shortcuts.firstOrNull { it.id == id }

    fun removingShortcut(id: String): DockLayout =
        copy(shortcuts = shortcuts.filterNot { it.id == id }, order = order - id, hidden = hidden - id)

    fun pins(host: String): List<PinnedApp> = pinned[host].orEmpty()

    fun withPins(apps: List<PinnedApp>, host: String): DockLayout =
        copy(pinned = if (apps.isEmpty()) pinned - host else pinned + (host to apps))

    fun togglingPin(app: PinnedApp, host: String): DockLayout {
        val apps = pins(host)
        val without = apps.filterNot { it.bundleIdentifier == app.bundleIdentifier }
        return withPins(if (without.size < apps.size) without else apps + app, host)
    }

    /**
     * The four arrows of a dock arranged before they became one button: it stands where the first of them did, and is left
     * out only if all four were.
     */
    internal fun joiningArrows(): DockLayout {
        val arrows = DockButton.ARROWS.id
        val first = order.firstOrNull(FOUR_ARROWS::contains).takeUnless { arrows in order }
        return copy(
            order = order.mapNotNull { id -> if (id == first) arrows else id.takeUnless(FOUR_ARROWS::contains) },
            hidden = hidden - FOUR_ARROWS + setOf(arrows).filter { hidden.containsAll(FOUR_ARROWS) },
        )
    }

    companion object {
        private val FOUR_ARROWS = setOf("left", "up", "down", "right")

        const val STORAGE_KEY = "dockLayout"
    }
}
