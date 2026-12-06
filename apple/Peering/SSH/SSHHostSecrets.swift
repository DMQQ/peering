import SSHCore

struct SSHHostSecrets {
    /// One field rather than a password and a key, as in ``SSHCredential``: two optional fields could hand over both.
    var credential: SSHSecretChange
    /// Meaningless for a key, which is always kept.
    var rememberPassword: Bool
    var passcode: String?
}

/// Three cases, not an `SSHCredential?`: an optional cannot tell "changed nothing" from "took the key away". One must not write the keychain (a write per port edit can lose a key replaced meanwhile), the other must remove the entry.
enum SSHSecretChange {
    case unchanged
    case use(SSHCredential)
    case forget
}
