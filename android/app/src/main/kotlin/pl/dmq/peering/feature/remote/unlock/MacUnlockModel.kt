package pl.dmq.peering.feature.remote.unlock

import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import pl.dmq.peering.session.unlock.MacPasswordPurpose
import pl.dmq.peering.session.unlock.MacPasswordStore
import pl.dmq.peering.session.unlock.MacUnlockCopy
import pl.dmq.peering.session.unlock.MacUnlockPrimary

/** Why the sheet shows an error under the field. */
internal enum class UnlockFailure { DeviceUnlockFailed, StillLocked, StillAsking }

internal data class MacUnlockUi(
    val purpose: MacPasswordPurpose,
    val hasSavedPassword: Boolean = false,
    val deviceUnlockAvailable: Boolean = false,
    val isEnteringPassword: Boolean = false,
    val password: String = "",
    val remembersPassword: Boolean = true,
    val isWorking: Boolean = false,
    val failure: UnlockFailure? = null,
) {
    val primary: MacUnlockPrimary
        get() = if (isEnteringPassword) MacUnlockPrimary.EnterPassword else MacUnlockCopy.primary(hasSavedPassword, deviceUnlockAvailable)

    val canSubmit: Boolean get() = !isWorking && (!isEnteringPassword || password.isNotEmpty())
}

/** The device's own unlock (fingerprint, face, or screen lock), asked before a saved password is released. */
internal fun interface DeviceConfirmation {
    suspend fun confirm(): Boolean
}

/**
 * What the sheet does, without a screen: type a password once, or release the saved one behind the device's unlock.
 * The sheet stays up until the computer reports the lock gone, which closes it from outside; a few seconds of the
 * same notice afterwards means the password was wrong.
 */
internal class MacUnlockModel(
    purpose: MacPasswordPurpose,
    private val hostId: String,
    private val passwords: MacPasswordStore,
    private val device: DeviceConfirmation,
    private val deviceUnlockAvailable: Boolean,
    private val scope: CoroutineScope,
    private val storage: CoroutineDispatcher,
    private val typePassword: suspend (String) -> Unit,
    private val savedPasswordFailed: () -> Unit,
    private val waitForTheComputer: suspend () -> Unit = { delay(STILL_WAITING_MILLIS) },
) {
    private val mutable = MutableStateFlow(MacUnlockUi(purpose, deviceUnlockAvailable = deviceUnlockAvailable))

    val state: StateFlow<MacUnlockUi> = mutable.asStateFlow()

    private val purpose get() = mutable.value.purpose

    fun load() {
        scope.launch {
            val saved = withContext(storage) { passwords.hasPassword(hostId) }
            mutable.update { it.copy(hasSavedPassword = saved) }
        }
    }

    fun onPasswordChange(text: String) = mutable.update { it.copy(password = text, failure = null) }

    fun onRememberChange(remember: Boolean) = mutable.update { it.copy(remembersPassword = remember) }

    fun startEntering() = mutable.update { it.copy(failure = null, isEnteringPassword = true) }

    fun primaryAction() {
        if (mutable.value.isWorking) return
        when (mutable.value.primary) {
            MacUnlockPrimary.EnterPassword -> if (mutable.value.isEnteringPassword) submitTyped() else startEntering()
            MacUnlockPrimary.UseSavedPassword -> useSavedPassword()
        }
    }

    fun submitTyped() {
        val current = mutable.value
        if (current.password.isEmpty() || current.isWorking) return
        scope.launch {
            // Typed anyway when it cannot be kept: a phone with no secure storage can still unlock this once.
            if (current.remembersPassword && !withContext(storage) { passwords.save(current.password, hostId) }) savedPasswordFailed()
            type(current.password)
        }
    }

    private fun useSavedPassword() {
        mutable.update { it.copy(failure = null) }
        scope.launch {
            if (!device.confirm()) {
                mutable.update { it.copy(failure = UnlockFailure.DeviceUnlockFailed) }
                return@launch
            }
            val saved = withContext(storage) { passwords.password(hostId) }
            if (saved == null) {
                mutable.update { it.copy(hasSavedPassword = false) }
                startEntering()
            } else {
                type(saved)
            }
        }
    }

    private suspend fun type(secret: String) {
        mutable.update { it.copy(failure = null, isWorking = true) }
        typePassword(secret)
        waitForTheComputer()
        val failure = if (purpose == MacPasswordPurpose.Unlock) UnlockFailure.StillLocked else UnlockFailure.StillAsking
        mutable.update { it.copy(isWorking = false, password = "", failure = failure, isEnteringPassword = true) }
    }

    companion object {
        const val STILL_WAITING_MILLIS = 5_000L
    }
}
