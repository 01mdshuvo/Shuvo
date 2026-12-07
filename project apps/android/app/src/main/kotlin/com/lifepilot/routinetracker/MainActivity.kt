package com.lifepilot.routinetracker

import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.PowerManager
import android.provider.Settings
import android.view.WindowManager
import com.lifepilot.routinetracker.alarm.AlarmActions
import com.lifepilot.routinetracker.alarm.AlarmScheduler
import com.lifepilot.routinetracker.alarm.AlarmStore
import com.lifepilot.routinetracker.alarm.Notifier
import com.lifepilot.routinetracker.alarm.toMap
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "lifepilot/alarm"

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        showOverLockScreenIfAlarm(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        showOverLockScreenIfAlarm(intent)
    }

    @Suppress("DEPRECATION")
    private fun showOverLockScreenIfAlarm(i: Intent?) {
        if (i?.hasExtra(Notifier.EXTRA_ID) == true) {
            window.addFlags(
                WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                    WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON or
                    WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
            )
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        Notifier.ensureChannels(applicationContext)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName).setMethodCallHandler { call, result ->
            try {
                handle(call, result)
            } catch (e: Exception) {
                result.error("native_error", e.message, null)
            }
        }
    }

    @Suppress("UNCHECKED_CAST")
    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        val ctx = applicationContext
        val store = AlarmStore.get(ctx)
        when (call.method) {
            "upsertAlarms" -> {
                val list = call.argument<List<Map<String, Any?>>>("alarms") ?: emptyList()
                val n = store.inTransaction { list.count { store.upsert(it) } }
                AlarmScheduler.rescheduleNext(ctx)
                result.success(n)
            }
            "cancelSource" -> {
                val id = call.argument<Number>("sourceId")?.toLong() ?: -1L
                store.cancelSource(call.argument<String>("source") ?: "", id)
                AlarmScheduler.rescheduleNext(ctx)
                result.success(null)
            }
            "cancelAll" -> {
                store.cancelAll()
                AlarmScheduler.rescheduleNext(ctx)
                result.success(null)
            }
            "getStatus" -> result.success(status(ctx, store))
            "getRinging" -> result.success(store.ringing().map { it.toMap() })
            "alarmAction" -> {
                val id = call.argument<Number>("id")?.toLong() ?: -1L
                result.success(AlarmActions.apply(ctx, id, call.argument<String>("action") ?: ""))
            }
            "drainHistory" -> result.success(store.drainHistory())
            "consumeRefillFlag" -> {
                val p = ctx.getSharedPreferences("lp_native", Context.MODE_PRIVATE)
                val flag = p.getBoolean("needs_refill", false)
                p.edit().putBoolean("needs_refill", false).apply()
                result.success(flag)
            }
            "openExactAlarmSettings" -> {
                if (Build.VERSION.SDK_INT >= 31) {
                    startActivity(Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, Uri.parse("package:$packageName")))
                }
                result.success(null)
            }
            "openBatterySettings" -> {
                try {
                    startActivity(Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS, Uri.parse("package:$packageName")))
                } catch (e: Exception) {
                    startActivity(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
                }
                result.success(null)
            }
            "openNotificationSettings" -> {
                startActivity(Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, packageName))
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun status(ctx: Context, store: AlarmStore): Map<String, Any?> {
        val nm = ctx.getSystemService(NotificationManager::class.java)
        val pm = ctx.getSystemService(PowerManager::class.java)
        return mapOf(
            "sdk" to Build.VERSION.SDK_INT,
            "manufacturer" to Build.MANUFACTURER,
            "canExact" to AlarmScheduler.canExact(ctx),
            "notificationsEnabled" to nm.areNotificationsEnabled(),
            "ignoringBattery" to pm.isIgnoringBatteryOptimizations(ctx.packageName),
            "fullScreenIntent" to (Build.VERSION.SDK_INT < 34 || nm.canUseFullScreenIntent()),
            "nextAlarmAt" to store.nextPending()?.triggerAt,
            "nextAlarmTitle" to store.nextPending()?.title,
            "pendingCount" to store.pendingCount(),
        )
    }
}
