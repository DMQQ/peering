package pl.dmq.peering.session.terminal

/** The command being typed straight into a shell, followed for its history and tab name. */
class TypedLine {
    private val text = StringBuilder()
    private var isLost = false

    fun type(added: String) {
        text.append(added)
    }

    fun delete() {
        if (text.isNotEmpty()) text.setLength(text.offsetByCodePoints(text.length, -1))
    }

    /** A key that moves or completes on the far end: what the line holds is no longer known. */
    fun abandon() {
        isLost = true
    }

    /** The finished line on Return, or null when there is none worth keeping. */
    fun submit(): String? {
        val line = text.toString().takeUnless { isLost || it.isEmpty() }
        text.setLength(0)
        isLost = false
        return line
    }
}
