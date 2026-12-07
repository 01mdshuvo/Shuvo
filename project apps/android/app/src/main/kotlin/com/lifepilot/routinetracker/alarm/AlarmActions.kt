package com.lifepilot.routinetracker.alarm

import android.app.NotificationManager
import android.content.ContentValues
import android.content.Context
import android.content.Intent

object AlarmActions {
    const val PREFIX = "com.lifepilot.routinetracker.alarm."

    /** action: stop | snooze | done. Used by notification buttons and by the Flutter UI. */
    fun apply(ctx: Context, id: Long, action: String): Boolean {
        val store = AlarmStore.get(ctx)
        val a = store.byId(id) ?: return false
        val now = System.currentTimeMillis()
        val cv = ContentValues()
        val hist: String
        when (action) {
            "stop" -> { cv.put("status", "stopped"); cv.put("ringing", 0); hist = "stopped" }
            "done" -> { cv.put("status", "done"); cv.put("ringing", 0); hist = "done" }
            "snooze" -> {
                cv.put("status", "pending"); cv.put("ringing", 0); cv.put("repeat_index", 0)
                cv.put("trigger_at", now + a.snoozeMin * 60_000L)
                hist = "snoozed"
            }
            else -> return false
        }
        store.update(id, cv)
        store.addHistory(a, hist)
        ctx.getSystemService(NotificationManager::class.java).cancel(id.toInt())
        AlarmScheduler.rescheduleNext(ctx)
        if (AlarmService.running) {
            ctx.startService(Intent(ctx, AlarmService::class.java).setAction(AlarmService.ACTION_REFRESH))
        }
        return true
    }
}
