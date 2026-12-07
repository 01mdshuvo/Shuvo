package com.lifepilot.routinetracker.alarm

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

class AlarmActionReceiver : BroadcastReceiver() {
    override fun onReceive(ctx: Context, intent: Intent) {
        val action = intent.action?.removePrefix(AlarmActions.PREFIX) ?: return
        val id = intent.getLongExtra(Notifier.EXTRA_ID, -1L)
        if (id >= 0) AlarmActions.apply(ctx, id, action)
    }
}
