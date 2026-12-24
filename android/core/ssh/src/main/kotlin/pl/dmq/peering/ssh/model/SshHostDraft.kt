package pl.dmq.peering.ssh.model

/** What stops a server being saved, named so the form can say it rather than leave its button dead. */
enum class SshHostDraftProblem { MISSING_HOST, MISSING_USER, BAD_PORT, PASSCODE_NOT_SET, KEY_NOT_ADDED }

/** Where a numbered setup step stands. */
enum class SshSetupStepState { DONE, CURRENT, PENDING }

/** What saving does to the saved sign-in. */
sealed interface SshSecretChange {
    data object Unchanged : SshSecretChange

    data object Forget : SshSecretChange

    data class Use(val credential: SshCredential) : SshSecretChange
}

object SshHostDraft {
    /** An empty password box keeps what is saved: forgetting is the card's own menu. */
    fun secretChange(method: SshAuthMethod, password: String, key: SshKeyPair?, keyChanged: Boolean): SshSecretChange = when {
        method == SshAuthMethod.PASSWORD ->
            if (password.isEmpty()) SshSecretChange.Unchanged else SshSecretChange.Use(SshCredential.Password(password))
        !keyChanged -> SshSecretChange.Unchanged
        key == null -> SshSecretChange.Forget
        else -> SshSecretChange.Use(SshCredential.Key(key))
    }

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

    /** Where, who, how to sign in, lock. The first unfinished step is the current one. */
    fun stepStates(hostname: String, username: String, port: String, hasSignIn: Boolean, hasLock: Boolean): List<SshSetupStepState> {
        val finished = listOf(hostname.isNotBlank() && port(port) != null, username.isNotBlank(), hasSignIn, hasLock)
        val current = finished.indexOf(false).takeIf { it >= 0 } ?: finished.size
        return finished.indices.map {
            if (it < current) SshSetupStepState.DONE else if (it == current) SshSetupStepState.CURRENT else SshSetupStepState.PENDING
        }
    }
}
