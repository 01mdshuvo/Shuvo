package com.lifepilot.routinetracker.alarm

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/** Reboot, app update, timezone/time/date change, exact-alarm permission change. */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(ctx: Context, intent: Intent) {
        when (intent.action) {
            Intent.ACTION_TIMEZONE_CHANGED, Intent.ACTION_TIME_CHANGED, Intent.ACTION_DATE_CHANGED ->
                AlarmStore.get(ctx).recalcWallClock()
        }
        Notifier.ensureChannels(ctx)
        AlarmScheduler.rescheduleNext(ctx)
        // Flutter tops up prayer times / new days the next time the app opens.
        ctx.getSharedPreferences("lp_native", Context.MODE_PRIVATE)
            .edit().putBoolean("needs_refill", true).apply()
    }
}
