package pl.dmq.peering.wire

import kotlinx.serialization.Serializable

/** The application in front on the computer and its focused window. Sent only to a phone whose hello asked for it. */
@Serializable
data class FrontmostApp(
    val name: String? = null,
    val bundleIdentifier: String? = null,
    /** Private to the person: never logged. */
    val windowTitle: String? = null,
) {
    override fun toString(): String = "FrontmostApp(name=$name, bundleIdentifier=$bundleIdentifier)"
}
