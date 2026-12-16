package pl.dmq.peering.session.unlock

import kotlinx.coroutines.delay
import pl.dmq.peering.wire.RemoteCommand

/** Types a password into the computer through the same command path as the keyboard. */
class MacPasswordTyper(
    private val send: (RemoteCommand) -> Unit,
    private val pause: suspend (millis: Long) -> Unit = { delay(it) },
) {
    /**
     * Puts the lock screen in view, wakes it, then types the password and Return. [showLockScreen] is called first and
     * does nothing when the picture already shows the locked display.
     */
    suspend fun unlock(password: String, showLockScreen: () -> Unit) {
        showLockScreen()
        MacUnlockKeystrokes.wake.forEach(send)
        // A sleeping display takes a moment to light and focus the password field; keys sent sooner are lost.
        pause(WAKE_MILLIS)
        type(password)
    }

    /** A password window already has the focus and the computer is awake, so the keys go straight in. */
    fun authorize(password: String) = type(password)

    private fun type(password: String) = MacUnlockKeystrokes.typing(password).forEach(send)

    companion object {
        const val WAKE_MILLIS = 700L
    }
}
