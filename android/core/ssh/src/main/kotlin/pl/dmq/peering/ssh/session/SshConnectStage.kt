package pl.dmq.peering.ssh.session

/** How far a dial has got, as far as the session can actually observe it. Declared in order. */
enum class SshConnectStage { REACHING, SIGNING_IN, OPENING_SHELL }
