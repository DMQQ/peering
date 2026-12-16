package pl.dmq.peering.feature.remote.unlock

import android.content.Context
import androidx.fragment.app.FragmentActivity
import kotlin.coroutines.resume
import kotlinx.coroutines.suspendCancellableCoroutine
import pl.dmq.peering.ui.wiring.DeviceUnlock
import pl.dmq.peering.ui.wiring.findActivity

/** The system's unlock prompt, titled with what the password is for. False when there is no activity to host it or the person did not unlock. */
internal fun deviceConfirmation(context: Context, title: String) = DeviceConfirmation {
    val activity = context.findActivity() as? FragmentActivity ?: return@DeviceConfirmation false
    suspendCancellableCoroutine { answer ->
        DeviceUnlock.prompt(activity, title) { unlocked -> if (answer.isActive) answer.resume(unlocked) }
    }
}
