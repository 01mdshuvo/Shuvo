package com.lifepilot.routinetracker.alarm

import android.app.Service
import android.content.ContentValues
import android.content.Intent
import android.content.pm.ServiceInfo
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager

/**
 * Foreground service that plays the alarm sound + vibration. It never decides anything:
 * it always shows whatever the store says is ringing, so Stop/Snooze/Done just update the
 * store and send ACTION_REFRESH.
 */
class AlarmService : Service() {
    companion object {
        @Volatile var running = false
        const val ACTION_REFRESH = "com.lifepilot.routinetracker.REFRESH"
    }

    private var player: MediaPlayer? = null
    private var playingId = -1L
    private var vibrator: Vibrator? = null
    private var wake: PowerManager.WakeLock? = null
    private val handler = Handler(Looper.getMainLooper())
    private val timeout = Runnable { onTimeout() }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        running = true
        Notifier.ensureChannels(this)
        refresh()
        return START_NOT_STICKY
    }

    private fun refresh() {
        val list = AlarmStore.get(this).ringing()
        val first = list.firstOrNull()
        val n = if (first != null) Notifier.buildRinging(this, first, list.size - 1) else Notifier.buildIdle(this)
        if (Build.VERSION.SDK_INT >= 29) {
            startForeground(Notifier.FG_ID, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK)
        } else {
            startForeground(Notifier.FG_ID, n)
        }
        if (first == null) { shutdown(); return }

        startSound(first)
        handler.removeCallbacks(timeout)
        val ms = if (first.repeatInterval > 0) minOf(60_000L, first.repeatInterval * 60_000L - 5_000L) else 60_000L
        handler.postDelayed(timeout, ms)
    }

    private fun startSound(a: AlarmRow) {
        if (playingId == a.id && player != null) return
        stopSound()
        playingId = a.id
        if (wake == null) {
            wake = getSystemService(PowerManager::class.java)
                .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "lifepilot:alarm")
                .also { it.acquire(75_000L) }
        }
        val attrs = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_ALARM)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()
        val candidates = listOfNotNull(
            a.soundUri?.takeIf { it.isNotBlank() }?.let { Uri.parse(it) },
            RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM),
            RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION),
        )
        for (u in candidates) {
            val p = MediaPlayer()
            try {
                p.setAudioAttributes(attrs)
                p.setDataSource(this, u)
                p.isLooping = true
                p.prepare()
                p.start()
                player = p
                break
            } catch (e: Exception) {
                p.release()
            }
        }
        if (a.vibrate) vibrate()
    }

    @Suppress("DEPRECATION")
    private fun vibrate() {
        val v: Vibrator = if (Build.VERSION.SDK_INT >= 31) {
            getSystemService(VibratorManager::class.java).defaultVibrator
        } else {
            getSystemService(VIBRATOR_SERVICE) as Vibrator
        }
        vibrator = v
        v.vibrate(VibrationEffect.createWaveform(longArrayOf(0, 700, 500), 0))
    }

    private fun stopSound() {
        try { player?.stop() } catch (e: Exception) { /* already stopped */ }
        player?.release()
        player = null
        playingId = -1L
        vibrator?.cancel()
    }

    /** Nobody responded. Last ring => missed. Otherwise the next repeat is already queued. */
    private fun onTimeout() {
        val store = AlarmStore.get(this)
        for (a in store.ringing()) {
            val last = a.status == "fired"
            store.update(a.id, ContentValues().apply {
                put("ringing", 0)
                if (last) put("status", "missed")
            })
            if (last) store.addHistory(a, "missed")
            Notifier.postMissed(this, a, !last)
        }
        shutdown()
    }

    private fun shutdown() {
        handler.removeCallbacks(timeout)
        stopSound()
        wake?.let { if (it.isHeld) it.release() }
        wake = null
        stopForeground(STOP_FOREGROUND_REMOVE)
        running = false
        stopSelf()
    }

    override fun onDestroy() {
        handler.removeCallbacks(timeout)
        stopSound()
        wake?.let { if (it.isHeld) it.release() }
        running = false
        super.onDestroy()
    }
}
