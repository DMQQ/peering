package pl.dmq.peering.feature.stage

import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.geometry.Rect

/** A card on its way to the connecting screen or back: [card] and its little [screen] in window coordinates. */
internal data class Lift(val hostId: String, val name: String, val card: Rect, val screen: Rect, val returning: Boolean = false)

/** Remembers where the computers' cards are, so the connecting screen can open out of the tapped one and close back into it. */
@Stable
internal class CardLift {
    private val cards = mutableMapOf<String, Pair<Rect, Rect>>()
    private var opened: Lift? = null

    var current by mutableStateOf<Lift?>(null)
        private set

    fun note(hostId: String, card: Rect, screen: Rect) {
        cards[hostId] = card to screen
    }

    fun open(hostId: String, name: String) {
        val (card, screen) = cards[hostId] ?: return
        opened = Lift(hostId, name, card, screen)
        current = opened
    }

    /** For an attempt that was given up on: a success never comes back to the card. */
    fun giveBack(hostId: String?) {
        val lift = opened?.takeIf { it.hostId == hostId } ?: return
        opened = null
        current = lift.copy(returning = true)
    }

    fun done() {
        current = null
    }
}

/** Absent outside the Connect tab, where a card is only drawn. */
internal val LocalCardLift = staticCompositionLocalOf<CardLift?> { null }
