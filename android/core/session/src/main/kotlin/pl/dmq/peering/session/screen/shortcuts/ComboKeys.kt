package pl.dmq.peering.session.screen.shortcuts

/** The keys that finish a combo, by their Mac virtual keycodes. */
object ComboKeys {
    data class Key(val label: String, val keyCode: Int)

    val letters: List<Key> = listOf(
        "Q" to 12, "W" to 13, "E" to 14, "R" to 15, "T" to 17, "Y" to 16, "U" to 32, "I" to 34, "O" to 31, "P" to 35,
        "A" to 0, "S" to 1, "D" to 2, "F" to 3, "G" to 5, "H" to 4, "J" to 38, "K" to 40, "L" to 37,
        "Z" to 6, "X" to 7, "C" to 8, "V" to 9, "B" to 11, "N" to 45, "M" to 46,
    ).map { Key(it.first, it.second) }

    val digits: List<Key> = listOf(
        "1" to 18, "2" to 19, "3" to 20, "4" to 21, "5" to 23, "6" to 22, "7" to 26, "8" to 28, "9" to 25, "0" to 29,
    ).map { Key(it.first, it.second) }

    val symbols: List<Key> = listOf(
        "-" to 27, "=" to 24, "[" to 33, "]" to 30, ";" to 41, "'" to 39, "," to 43, "." to 47, "/" to 44, "\\" to 42,
        "`" to 50, "space" to 49,
    ).map { Key(it.first, it.second) }

    val all: List<Key> = digits + letters + symbols
}
