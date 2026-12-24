package pl.dmq.peering.background

import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import pl.dmq.peering.DebugLog
import pl.dmq.peering.R
import pl.dmq.peering.session.relay.FreeTrial

private const val CHANNEL = "trial"
private const val NOTICE_ID = 3

/** The "it ends soon" notice a free trial is promised. An inexact alarm: a few hours either way changes nothing. */
internal object TrialReminderScheduler {
    fun schedule(context: Context, trialDays: Int, startMillis: Long = System.currentTimeMillis()) {
        val due = FreeTrial.reminderAtMillis(startMillis, trialDays) ?: return
        val alarms = context.getSystemService(AlarmManager::class.java) ?: return
        val intent = Intent(context, TrialReminderReceiver::class.java)
        val pending = PendingIntent.getBroadcast(context, 0, intent, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, due, pending)
    }
}

/** A restart of the phone drops the alarm; the notice is a courtesy and Play sends its own receipts. */
class TrialReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val manager = NotificationManagerCompat.from(context)
        if (!manager.areNotificationsEnabled()) return
        val title = context.getString(R.string.gate_trial_ends_title)
        context.getSystemService(NotificationManager::class.java)
            ?.createNotificationChannel(NotificationChannel(CHANNEL, title, NotificationManager.IMPORTANCE_DEFAULT))
        val open = context.packageManager.getLaunchIntentForPackage(context.packageName)
        val notification = NotificationCompat.Builder(context, CHANNEL)
            .setSmallIcon(R.drawable.ic_widget_computer)
            .setContentTitle(title)
            .setContentText(context.getString(R.string.gate_trial_ends_body))
            .setStyle(NotificationCompat.BigTextStyle().bigText(context.getString(R.string.gate_trial_ends_body)))
            .setAutoCancel(true)
            .setContentIntent(open?.let { PendingIntent.getActivity(context, 0, it, PendingIntent.FLAG_IMMUTABLE) })
            .build()
        try {
            manager.notify(NOTICE_ID, notification)
        } catch (denied: SecurityException) {
            DebugLog.w("PeeringNotices", { "the notification permission was withdrawn before the trial reminder" }, denied)
        }
    }
}
