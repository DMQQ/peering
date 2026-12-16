package pl.dmq.peering.feature.remote.unlock

import pl.dmq.peering.session.unlock.MacPasswordStore
import pl.dmq.peering.session.unlock.MacUnlockCoordinator

/** What the password sheet shares across sessions: which computer's sheet is up, and the passwords kept for next time. */
internal class MacUnlockServices(val coordinator: MacUnlockCoordinator, val passwords: MacPasswordStore)
