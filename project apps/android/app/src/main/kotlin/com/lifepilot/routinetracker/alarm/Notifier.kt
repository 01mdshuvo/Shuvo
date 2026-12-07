package com.lifepilot.routinetracker.alarm

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import com.lifepilot.routinetracker.MainActivity

@Suppress("DEPRECATION")
object Notifier {
    const val CH_RING = "lp_alarm_ring"
    const val CH_REMIND = "lp_reminders"
    const val CH_MISSED = "lp_missed"
    const val FG_ID = 9001
    const val EXTRA_ID = "alarm_id"
    private const val FLAGS = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
    private const val ICON = android.R.drawable.ic_lock_idle_alarm

    fun ensureChannels(ctx: Context) {
        val nm = ctx.getSystemService(NotificationManager::class.java)
        val ring = NotificationChannel(CH_RING, "Alarms", NotificationManager.IMPORTANCE_HIGH).apply {
            description = "Ringing alarms (sound is played by the alarm service)"
            setSound(null, null)
            enableVibration(false)
            lockscreenVisibility = Notification.VISIBILITY_PUBLIC
        }
        val remind = NotificationChannel(CH_REMIND, "Reminders", NotificationManager.IMPORTANCE_HIGH).apply {
            description = "Pre-prayer, food and water reminders"
            enableVibration(true)
        }
        val missed = NotificationChannel(CH_MISSED, "Missed alarms", NotificationManager.IMPORTANCE_DEFAULT)
        nm.createNotificationChannels(listOf(ring, remind, missed))
    }

    private fun openApp(ctx: Context, id: Long): PendingIntent {
        val i = Intent(ctx, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            .putExtra(EXTRA_ID, id)
        return PendingIntent.getActivity(ctx, (id % 100000).toInt(), i, FLAGS)
    }

    private fun act(ctx: Context, id: Long, action: String, n: Int): PendingIntent {
        val i = Intent(ctx, AlarmActionReceiver::class.java)
            .setAction(AlarmActions.PREFIX + action)
            .putExtra(EXTRA_ID, id)
        return PendingIntent.getBroadcast(ctx, (id % 100000).toInt() * 10 + n, i, FLAGS)
    }

    fun buildRinging(ctx: Context, a: AlarmRow, more: Int): Notification {
        val open = openApp(ctx, a.id)
        return Notification.Builder(ctx, CH_RING)
            .setSmallIcon(ICON)
            .setContentTitle(a.title)
            .setContentText(a.message)
            .setStyle(Notification.BigTextStyle().bigText(a.message))
            .setSubText(if (more > 0) "আরও $more টি অ্যালার্ম" else null)
            .setCategory(Notification.CATEGORY_ALARM)
            .setOngoing(true)
            .setAutoCancel(false)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setContentIntent(open)
            .setFullScreenIntent(open, true)
            .addAction(0, "বন্ধ", act(ctx, a.id, "stop", 1))
            .addAction(0, "স্নুজ", act(ctx, a.id, "snooze", 2))
            .addAction(0, "সম্পন্ন", act(ctx, a.id, "done", 3))
            .build()
    }

    fun buildIdle(ctx: Context): Notification =
        Notification.Builder(ctx, CH_RING).setSmallIcon(ICON).setContentTitle("LifePilot").build()

    /** Single, non-repeating notification (pre-prayer reminders, water, food, fallback). */
    fun postReminder(ctx: Context, a: AlarmRow) {
        ensureChannels(ctx)
        val n = Notification.Builder(ctx, CH_REMIND)
            .setSmallIcon(ICON)
            .setContentTitle(a.title)
            .setContentText(a.message)
            .setStyle(Notification.BigTextStyle().bigText(a.message))
            .setAutoCancel(true)
            .setContentIntent(openApp(ctx, a.id))
            .addAction(0, "সম্পন্ন", act(ctx, a.id, "done", 3))
            .build()
        ctx.getSystemService(NotificationManager::class.java).notify(a.id.toInt(), n)
    }

    fun postMissed(ctx: Context, a: AlarmRow, willRepeat: Boolean) {
        ensureChannels(ctx)
        val n = Notification.Builder(ctx, CH_MISSED)
            .setSmallIcon(ICON)
            .setContentTitle(a.title)
            .setContentText(if (willRepeat) "বাজছিল, আবার বাজবে।" else "এই অ্যালার্মটি মিস হয়েছে।")
            .setAutoCancel(true)
            .setContentIntent(openApp(ctx, a.id))
            .addAction(0, "বন্ধ", act(ctx, a.id, "stop", 1))
            .addAction(0, "সম্পন্ন", act(ctx, a.id, "done", 3))
            .build()
        ctx.getSystemService(NotificationManager::class.java).notify(a.id.toInt(), n)
    }
}
