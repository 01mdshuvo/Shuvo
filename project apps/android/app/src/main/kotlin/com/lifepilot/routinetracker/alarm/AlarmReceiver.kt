package com.lifepilot.routinetracker.alarm

import android.content.BroadcastReceiver
import android.content.ContentValues
import android.content.Context
import android.content.Intent

/** Fired by AlarmManager. Handles every due alarm, then points AlarmManager at the next one. */
class AlarmReceiver : BroadcastReceiver() {
    companion object {
        private const val GRACE_MS = 10 * 60 * 1000L // later than this (phone was off) = missed
    }

    override fun onReceive(ctx: Context, intent: Intent) {
        val pending = goAsync()
        try {
            process(ctx)
        } finally {
            AlarmScheduler.rescheduleNext(ctx)
            pending.finish()
        }
    }

    private fun process(ctx: Context) {
        Notifier.ensureChannels(ctx)
        val store = AlarmStore.get(ctx)
        val now = System.currentTimeMillis()
        var anyRinging = false

        for (a in store.due(now + 1500)) {
            if (a.recurMask != 0 && !a.touched) store.generateNext(a)

            if (now - a.triggerAt > GRACE_MS) {
                store.update(a.id, ContentValues().apply { put("status", "missed"); put("touched", 1); put("ringing", 0) })
                store.addHistory(a, "missed")
                if (a.mode == "alarm") Notifier.postMissed(ctx, a, false)
                continue
            }

            if (a.mode == "notify") {
                store.update(a.id, ContentValues().apply { put("status", "fired"); put("touched", 1) })
                store.addHistory(a, "fired")
                Notifier.postReminder(ctx, a)
                continue
            }

            val more = a.repeatInterval > 0 && (a.repeatCount == 0 || a.repeatIndex < a.repeatCount)
            store.update(a.id, ContentValues().apply {
                put("ringing", 1); put("touched", 1)
                if (more) {
                    // Next repeat is queued NOW, so it still happens if the service gets killed.
                    put("repeat_index", a.repeatIndex + 1)
                    put("trigger_at", now + a.repeatInterval * 60_000L)
                } else {
                    put("status", "fired")
                }
            })
            store.addHistory(a, "fired")
            anyRinging = true
        }
        store.purgeOld()

        if (anyRinging) {
            try {
                ctx.startForegroundService(
                    Intent(ctx, AlarmService::class.java).setAction(AlarmService.ACTION_REFRESH)
                )
            } catch (e: Exception) {
                // Could not start the service: still show a heads-up notification.
                store.ringing().forEach { Notifier.postReminder(ctx, it) }
            }
        }
    }
}
