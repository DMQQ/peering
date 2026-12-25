package pl.dmq.peering.background

import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import androidx.core.app.ServiceCompat
import androidx.core.content.ContextCompat
import pl.dmq.peering.DebugLog
import pl.dmq.peering.session.notices.SessionCard

/**
 * Holds the process while a session is open and shows the ongoing notification. It does nothing else: the session
 * lives in the app's scope, and the service only keeps Android from stopping the process behind it.
 */
class SessionKeepAliveService : Service() {
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val card = SessionCard.decoded(intent?.getStringExtra(EXTRA_CARD))
        if (card == null) {
            stopSelf(startId)
            return START_NOT_STICKY
        }
        NoticeChannels.ensure(this)
        val type = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE else 0
        ServiceCompat.startForeground(this, NOTIFICATION_ID, SessionNotification.build(this, card), type)
        return START_NOT_STICKY
    }

    companion object {
        private const val EXTRA_CARD = "card"
        private const val NOTIFICATION_ID = 1
        private const val TAG = "PeeringKeepAlive"

        /**
         * Starts the service or updates its notification. Android refuses to start one from the background; the session
         * then simply lives as it did before the service existed. False when it did not start.
         */
        fun run(context: Context, card: SessionCard): Boolean {
            val intent = Intent(context, SessionKeepAliveService::class.java).putExtra(EXTRA_CARD, card.encoded())
            return try {
                ContextCompat.startForegroundService(context, intent)
                true
            } catch (refused: IllegalStateException) {
                DebugLog.w(TAG, { "the keep-alive service could not start" }, refused)
                false
            } catch (refused: SecurityException) {
                DebugLog.w(TAG, { "the keep-alive service was not allowed to start" }, refused)
                false
            }
        }

        fun stop(context: Context) {
            context.stopService(Intent(context, SessionKeepAliveService::class.java))
        }
    }
}
