package pl.dmq.peering.session.clipboard

/**
 * The phone's clipboard text once this app has read or written it, tied to that clip's timestamp. Reading the
 * clipboard shows the system's notice, so a clip nobody asked for is not read.
 */
class KnownPhoneText {
    private var stamp: Long? = null
    private var text: String? = null

    fun remember(stamp: Long, text: String) {
        this.stamp = stamp
        this.text = text
    }

    fun forget() {
        stamp = null
        text = null
    }

    fun textFor(stamp: Long): String? = text.takeIf { this.stamp == stamp }
}
