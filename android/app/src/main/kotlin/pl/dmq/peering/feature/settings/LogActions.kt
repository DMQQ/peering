package pl.dmq.peering.feature.settings

/** Sharing and emptying the kept log. Each answers false when the file could not be written or removed. */
class LogActions(
    val export: suspend (header: String) -> Boolean,
    val clear: () -> Boolean,
)
