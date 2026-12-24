package pl.dmq.peering.ssh.transport

/** What an ended shell offers, the first leading. One that was up, or that was closed cleanly, is only dialled again. */
fun endedRecoveries(failure: SshFailure?, wasLive: Boolean, signsInWithKey: Boolean): List<SshRecovery> =
    if (failure == null || wasLive) listOf(SshRecovery.RETRY) else failure.kind.recoveries(signsInWithKey)
