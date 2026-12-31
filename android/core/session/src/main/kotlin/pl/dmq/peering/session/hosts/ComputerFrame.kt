package pl.dmq.peering.session.hosts

/** The computer a paired host is drawn as. The names are stored. */
enum class ComputerFrame {
    MacBook,
    OlderMacBook,
    IMac,
    MacMini,
    WindowsPc;

    /** A Mac mini has no screen for a wallpaper: its whole box stands in for one. */
    val hasScreen: Boolean get() = this != MacMini

    companion object {
        /**
         * [model] is what the host calls itself: a product name (`MacBook Pro (14-inch, 2023)`), or the identifier of an
         * Intel Mac (`iMac19,1`), which has none. A host that named nothing keeps the MacBook every version before this drew.
         */
        fun of(model: String?, isWindows: Boolean): ComputerFrame {
            if (isWindows) return WindowsPc
            val name = model.orEmpty().lowercase().filterNot(Char::isWhitespace)
            return when {
                name.startsWith("imac") -> IMac
                BOXES.any(name::startsWith) -> MacMini
                name.startsWith("macbook") -> if (hasNotch(name)) MacBook else OlderMacBook
                else -> MacBook
            }
        }

        /** The 14-inch MacBook Pro always had one, the 16-inch from 2021, the Air from 2022. No year in the name is taken for a new Mac. */
        private fun hasNotch(name: String): Boolean {
            // Only an Intel Mac reports an identifier in place of a name, and none of those has a notch.
            if (INTEL_IDENTIFIER.containsMatchIn(name)) return false
            val year = YEAR.find(name)?.value?.toInt() ?: Int.MAX_VALUE
            if (name.startsWith("macbookpro")) return "13-inch" !in name && "15-inch" !in name && year >= 2021
            return name.startsWith("macbookair") && year >= 2022
        }

        private val BOXES = listOf("macmini", "macstudio", "macpro")
        private val INTEL_IDENTIFIER = Regex("^macbook(pro|air)?[0-9]")
        private val YEAR = Regex("20[0-9]{2}")
    }
}
