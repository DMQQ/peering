package pl.dmq.peering.ssh.model

/** What stops a server being saved, named so the form can say it rather than leave its button dead. */
enum class SshHostDraftProblem { MISSING_HOST, MISSING_USER, BAD_PORT, PASSCODE_NOT_SET, KEY_NOT_ADDED }

object SshHostDraft {
    fun port(text: String): Int? = text.trim().toIntOrNull()?.takeIf { it in 1..65535 }

    /** The first problem in the order the form shows its fields, so the sentence points at the highest one to fix. */
    fun problem(hostname: String, username: String, port: String, needsPasscode: Boolean, needsKey: Boolean): SshHostDraftProblem? = when {
        hostname.isBlank() -> SshHostDraftProblem.MISSING_HOST
        port(port) == null -> SshHostDraftProblem.BAD_PORT
        username.isBlank() -> SshHostDraftProblem.MISSING_USER
        needsPasscode -> SshHostDraftProblem.PASSCODE_NOT_SET
        needsKey -> SshHostDraftProblem.KEY_NOT_ADDED
        else -> null
    }
}
