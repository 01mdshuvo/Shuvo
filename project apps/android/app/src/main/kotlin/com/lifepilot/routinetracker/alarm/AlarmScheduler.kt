package com.lifepilot.routinetracker.alarm

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import com.lifepilot.routinetracker.MainActivity

object AlarmScheduler {
    const val ACTION_FIRE = "com.lifepilot.routinetracker.FIRE"
    private const val REQ_FIRE = 7001
    private const val FLAGS = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE

    fun canExact(ctx: Context): Boolean {
        if (Build.VERSION.SDK_INT < 31) return true
        return ctx.getSystemService(AlarmManager::class.java).canScheduleExactAlarms()
    }

    private fun firePi(ctx: Context): PendingIntent =
        PendingIntent.getBroadcast(
            ctx, REQ_FIRE, Intent(ctx, AlarmReceiver::class.java).setAction(ACTION_FIRE), FLAGS
        )

    private fun showPi(ctx: Context): PendingIntent =
        PendingIntent.getActivity(ctx, 0, Intent(ctx, MainActivity::class.java), FLAGS)

    /** Points AlarmManager at the earliest pending alarm. Safe to call any time. */
    fun rescheduleNext(ctx: Context) {
        val am = ctx.getSystemService(AlarmManager::class.java)
        val pi = firePi(ctx)
        val next = AlarmStore.get(ctx).nextPending()
        if (next == null) {
            am.cancel(pi)
            return
        }
        val at = maxOf(next.triggerAt, System.currentTimeMillis() + 1000)
        try {
            when {
                !canExact(ctx) -> am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pi)
                next.highPriority -> am.setAlarmClock(AlarmManager.AlarmClockInfo(at, showPi(ctx)), pi)
                else -> am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pi)
            }
        } catch (e: SecurityException) {
            am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pi)
        }
    }
}
