package pl.dmq.peering.feature.settings

/** Dims the connected computer's displays. Offered only while a session is ready. */
class PrivacyMode(val enabled: Boolean, val onChange: (Boolean) -> Unit)
