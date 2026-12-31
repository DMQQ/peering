package pl.dmq.peering.ssh.transport

/** Why a connection gave no shell, in terms the user can act on. */
enum class SshFailureKind {
    NAME_NOT_FOUND,
    REFUSED,
    UNREACHABLE,
    TIMED_OUT,
    SIGN_IN_REJECTED,
    HOST_KEY_CHANGED,
    HOST_KEY_REJECTED,
    OTHER,

    ;

    /**
     * What a shell that ended this way offers, the first being the one to lead with. A changed key offers no plain retry,
     * which would only fail the same way.
     */
    fun recoveries(signsInWithKey: Boolean): List<SshRecovery> = when (this) {
        HOST_KEY_CHANGED -> listOf(SshRecovery.FORGET_KEY, SshRecovery.EDIT)
        NAME_NOT_FOUND -> listOf(SshRecovery.EDIT, SshRecovery.RETRY)
        SIGN_IN_REJECTED -> if (signsInWithKey) listOf(SshRecovery.RETRY, SshRecovery.EDIT) else listOf(SshRecovery.ASK_PASSWORD, SshRecovery.EDIT)
        REFUSED, UNREACHABLE, TIMED_OUT, HOST_KEY_REJECTED, OTHER -> listOf(SshRecovery.RETRY, SshRecovery.EDIT)
    }
}

enum class SshRecovery {
    RETRY,

    /** Dial again after asking for the password, since the stored one was just turned down. */
    ASK_PASSWORD,

    /** Forget the pinned key so the next dial asks about the new one at first sight. */
    FORGET_KEY,
    EDIT,
}

/** The kind of failure this is. A transport failure carries the kind its cause gave it. */
val SshFailure.kind: SshFailureKind
    get() = when (this) {
        is SshFailure.HostKeyRejected -> SshFailureKind.HOST_KEY_REJECTED
        is SshFailure.HostKeyChanged -> SshFailureKind.HOST_KEY_CHANGED
        is SshFailure.AuthenticationFailed -> SshFailureKind.SIGN_IN_REJECTED
        is SshFailure.TimedOut -> SshFailureKind.TIMED_OUT
        is SshFailure.Transport -> kind
        is SshFailure.Browse, is SshFailure.Forward, is SshFailure.NotConnected, is SshFailure.HostKeysUnreadable -> SshFailureKind.OTHER
    }
