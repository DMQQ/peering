package pl.dmq.peering.session.pairing

/** The digits typed so far and which box the next keystroke lands in (PeeringKit PairingCodeEditing). */
data class PairingCodeEditing(val text: String, val selected: Int) {
    constructor(text: String = "") : this(text, minOf(text.length, COUNT - 1))

    fun select(index: Int): PairingCodeEditing = copy(selected = minOf(index, text.length, COUNT - 1))

    /** Removes the selected box's digit, or the last one from the empty box after them. */
    fun deleteBackward(): PairingCodeEditing {
        if (text.isEmpty()) return this
        val index = minOf(selected, text.length - 1)
        val next = text.removeRange(index, index + 1)
        return PairingCodeEditing(next, minOf(index, next.length))
    }

    fun type(digit: Char): PairingCodeEditing {
        if (!digit.isDigit()) return this
        val next = (if (selected < text.length) text.replaceRange(selected, selected + 1, digit.toString()) else text + digit).take(COUNT)
        return PairingCodeEditing(next, minOf(selected + 1, COUNT - 1, next.length))
    }

    /** A whole code at once, from a paste or the one-time code suggestion, replaces everything. */
    fun replace(code: String): PairingCodeEditing = PairingCodeEditing(code.filter(Char::isDigit).take(COUNT))

    companion object {
        const val COUNT = 6
    }
}
