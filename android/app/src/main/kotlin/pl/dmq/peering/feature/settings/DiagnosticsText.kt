package pl.dmq.peering.feature.settings

/** What Help puts in front of an exported log and attaches to a report (Diagnostics.swift): enough to answer the first questions about a failure. */
data class DiagnosticsFacts(
    val appVersion: String,
    val build: String,
    val deviceModel: String,
    val androidRelease: String,
    val protocolVersion: Int,
    val paidRelay: Boolean,
    val allowsRelay: Boolean,
    val deviceId: String,
    val state: String,
    val picturePath: String?,
    val lastFailure: String?,
    val pairedCount: Int,
    val terminals: Int,
    /** The newest first, one line each; only three are carried. */
    val recentSessions: List<String>,
)

internal fun diagnosticsText(facts: DiagnosticsFacts): String = buildList {
    add("Peering ${facts.appVersion} (${facts.build})")
    add("${facts.deviceModel}, Android ${facts.androidRelease}")
    add("App version: ${facts.protocolVersion} (the mobile and Mac apps must match)")
    add("")
    add("Plan: ${if (facts.paidRelay) "paid" else "free"}")
    add("Relay allowed: ${if (facts.allowsRelay) "yes" else "no"}")
    add("Device ID: ${facts.deviceId}")
    add("")
    add("State: ${facts.state}")
    add("Picture path: ${facts.picturePath ?: "none"}")
    add("Last failure: ${facts.lastFailure ?: "none"}")
    add("Paired Macs: ${facts.pairedCount}")
    add("Mac terminals open: ${facts.terminals}")
    add("")
    val recent = facts.recentSessions.take(3)
    if (recent.isEmpty()) {
        add("No sessions recorded yet.")
    } else {
        add("Last ${recent.size} session(s):")
        recent.forEach { add("  $it") }
    }
}.joinToString("\n")
