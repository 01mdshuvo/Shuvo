package com.lifepilot.routinetracker.alarm

import android.content.ContentValues
import android.content.Context
import android.database.Cursor
import android.database.DatabaseUtils
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import java.time.LocalDate
import java.time.LocalTime
import java.time.ZoneId

data class AlarmRow(
    val id: Long, val key: String, val source: String, val sourceId: Long, val slot: String,
    val triggerAt: Long, val title: String, val message: String, val mode: String,
    val repeatInterval: Int, val repeatCount: Int, val repeatIndex: Int, val snoozeMin: Int,
    val soundUri: String?, val vibrate: Boolean, val highPriority: Boolean,
    val wallClock: Boolean, val localDate: String?, val localMinutes: Int, val recurMask: Int,
    val status: String, val ringing: Boolean, val touched: Boolean,
)

fun AlarmRow.toMap(): Map<String, Any?> = mapOf(
    "id" to id, "key" to key, "source" to source, "sourceId" to sourceId, "title" to title,
    "message" to message, "triggerAt" to triggerAt, "status" to status,
    "ringing" to ringing, "repeatIndex" to repeatIndex,
)

/**
 * The native alarm queue. Lives in its own SQLite file so every receiver can use it
 * without Flutter. Only the EARLIEST pending alarm is given to AlarmManager (avoids the
 * 500-alarm limit); after it fires the next one is scheduled. `akey` is unique, which is
 * the duplicate-alarm guard. `id` doubles as AlarmManager/notification id.
 */
class AlarmStore private constructor(ctx: Context) :
    SQLiteOpenHelper(ctx.applicationContext, "alarm_queue.db", null, 1) {

    companion object {
        @Volatile private var inst: AlarmStore? = null
        fun get(ctx: Context): AlarmStore =
            inst ?: synchronized(this) { inst ?: AlarmStore(ctx).also { inst = it } }

        fun epochOf(date: LocalDate, minutes: Int): Long =
            date.atTime(LocalTime.of(minutes / 60, minutes % 60))
                .atZone(ZoneId.systemDefault()).toInstant().toEpochMilli()
    }

    override fun onCreate(db: SQLiteDatabase) {
        db.execSQL(
            """CREATE TABLE alarms (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                akey TEXT NOT NULL UNIQUE,
                source TEXT NOT NULL, source_id INTEGER NOT NULL DEFAULT 0, slot TEXT NOT NULL DEFAULT '',
                trigger_at INTEGER NOT NULL, title TEXT NOT NULL DEFAULT '', message TEXT NOT NULL DEFAULT '',
                mode TEXT NOT NULL DEFAULT 'alarm',
                repeat_interval INTEGER NOT NULL DEFAULT 0, repeat_count INTEGER NOT NULL DEFAULT 0,
                repeat_index INTEGER NOT NULL DEFAULT 0, snooze_min INTEGER NOT NULL DEFAULT 5,
                sound_uri TEXT, vibrate INTEGER NOT NULL DEFAULT 1, high_priority INTEGER NOT NULL DEFAULT 1,
                wall_clock INTEGER NOT NULL DEFAULT 0, local_date TEXT, local_minutes INTEGER NOT NULL DEFAULT 0,
                recur_mask INTEGER NOT NULL DEFAULT 0,
                status TEXT NOT NULL DEFAULT 'pending', ringing INTEGER NOT NULL DEFAULT 0,
                touched INTEGER NOT NULL DEFAULT 0)"""
        )
        db.execSQL("CREATE INDEX idx_alarms_due ON alarms(status, trigger_at)")
        db.execSQL(
            """CREATE TABLE history (
                id INTEGER PRIMARY KEY AUTOINCREMENT, alarm_id INTEGER, akey TEXT, source TEXT,
                source_id INTEGER, title TEXT, action TEXT, scheduled_at INTEGER, at INTEGER,
                repeat_index INTEGER)"""
        )
    }

    override fun onUpgrade(db: SQLiteDatabase, oldV: Int, newV: Int) {
        // Additive only (ALTER TABLE ... ADD COLUMN). Never drop the queue.
    }

    private fun Cursor.row(): AlarmRow {
        fun l(n: String) = getLong(getColumnIndexOrThrow(n))
        fun i(n: String) = getInt(getColumnIndexOrThrow(n))
        fun s(n: String): String? = getString(getColumnIndexOrThrow(n))
        return AlarmRow(
            l("id"), s("akey") ?: "", s("source") ?: "", l("source_id"), s("slot") ?: "",
            l("trigger_at"), s("title") ?: "", s("message") ?: "", s("mode") ?: "alarm",
            i("repeat_interval"), i("repeat_count"), i("repeat_index"), i("snooze_min"),
            s("sound_uri"), i("vibrate") == 1, i("high_priority") == 1,
            i("wall_clock") == 1, s("local_date"), i("local_minutes"), i("recur_mask"),
            s("status") ?: "pending", i("ringing") == 1, i("touched") == 1,
        )
    }

    @Synchronized
    fun query(where: String, args: Array<String> = emptyArray(), order: String = "trigger_at ASC", limit: String? = null): List<AlarmRow> {
        val out = ArrayList<AlarmRow>()
        readableDatabase.query("alarms", null, where, args, null, null, order, limit).use { c ->
            while (c.moveToNext()) out.add(c.row())
        }
        return out
    }

    fun nextPending(): AlarmRow? = query("status='pending'", limit = "1").firstOrNull()
    fun due(until: Long): List<AlarmRow> = query("status='pending' AND trigger_at<=?", arrayOf(until.toString()))
    fun ringing(): List<AlarmRow> = query("ringing=1")
    fun byId(id: Long): AlarmRow? = query("id=?", arrayOf(id.toString())).firstOrNull()

    @Synchronized
    fun pendingCount(): Int =
        DatabaseUtils.queryNumEntries(readableDatabase, "alarms", "status='pending'").toInt()

    @Synchronized
    fun update(id: Long, cv: ContentValues) {
        writableDatabase.update("alarms", cv, "id=?", arrayOf(id.toString()))
    }

    /** Runs [block] in one transaction (hundreds of inserts in a few ms). */
    @Synchronized
    fun <T> inTransaction(block: () -> T): T {
        val db = writableDatabase
        db.beginTransaction()
        try {
            val r = block()
            db.setTransactionSuccessful()
            return r
        } finally {
            db.endTransaction()
        }
    }

    private fun n(v: Any?): Long = (v as? Number)?.toLong() ?: 0L
    private fun flag(v: Any?, def: Boolean): Int = if ((v as? Boolean) ?: def) 1 else 0

    /** Insert, or update only if the existing row is still untouched and pending. */
    @Synchronized
    fun upsert(m: Map<String, Any?>): Boolean {
        val key = m["key"] as? String ?: return false
        val cv = ContentValues().apply {
            put("akey", key)
            put("source", m["source"] as? String ?: "")
            put("source_id", n(m["sourceId"]))
            put("slot", m["slot"] as? String ?: "")
            put("trigger_at", n(m["triggerAt"]))
            put("title", m["title"] as? String ?: "")
            put("message", m["message"] as? String ?: "")
            put("mode", m["mode"] as? String ?: "alarm")
            put("repeat_interval", n(m["repeatInterval"]).toInt())
            put("repeat_count", n(m["repeatCount"]).toInt())
            put("snooze_min", n(m["snoozeMin"]).toInt().let { if (it > 0) it else 5 })
            put("sound_uri", m["soundUri"] as? String)
            put("vibrate", flag(m["vibrate"], true))
            put("high_priority", flag(m["highPriority"], true))
            put("wall_clock", flag(m["wallClock"], false))
            put("local_date", m["localDate"] as? String)
            put("local_minutes", n(m["localMinutes"]).toInt())
            put("recur_mask", n(m["recurMask"]).toInt())
        }
        val old = query("akey=?", arrayOf(key)).firstOrNull()
        if (old == null) {
            writableDatabase.insert("alarms", null, cv)
            return true
        }
        if (old.status != "pending" || old.touched || old.ringing) return false
        writableDatabase.update("alarms", cv, "id=?", arrayOf(old.id.toString()))
        return true
    }

    /** Native self-renewal: next day this routine runs. Ignored if the key already exists. */
    @Synchronized
    fun generateNext(a: AlarmRow) {
        val base = a.localDate?.let { LocalDate.parse(it) } ?: return
        if (a.recurMask == 0) return
        for (step in 1..7) {
            val d = base.plusDays(step.toLong())
            if (((a.recurMask shr (d.dayOfWeek.value - 1)) and 1) != 1) continue
            val cv = ContentValues().apply {
                put("akey", "${a.source}|${a.sourceId}|${a.slot}|$d")
                put("source", a.source); put("source_id", a.sourceId); put("slot", a.slot)
                put("trigger_at", epochOf(d, a.localMinutes))
                put("title", a.title); put("message", a.message); put("mode", a.mode)
                put("repeat_interval", a.repeatInterval); put("repeat_count", a.repeatCount)
                put("snooze_min", a.snoozeMin); put("sound_uri", a.soundUri)
                put("vibrate", if (a.vibrate) 1 else 0); put("high_priority", if (a.highPriority) 1 else 0)
                put("wall_clock", 1); put("local_date", d.toString())
                put("local_minutes", a.localMinutes); put("recur_mask", a.recurMask)
            }
            writableDatabase.insertWithOnConflict("alarms", null, cv, SQLiteDatabase.CONFLICT_IGNORE)
            return
        }
    }

    @Synchronized
    fun cancelSource(source: String, sourceId: Long) {
        if (sourceId < 0) {
            writableDatabase.delete("alarms", "source=? AND status='pending' AND ringing=0 AND touched=0", arrayOf(source))
        } else {
            writableDatabase.delete(
                "alarms", "source=? AND source_id=? AND status='pending' AND ringing=0 AND touched=0",
                arrayOf(source, sourceId.toString())
            )
        }
    }

    @Synchronized
    fun cancelAll() {
        writableDatabase.delete("alarms", "status='pending' AND ringing=0 AND touched=0", null)
    }

    /** Timezone/time changed: wall-clock alarms keep their local time of day. */
    @Synchronized
    fun recalcWallClock() {
        for (a in query("wall_clock=1 AND status='pending' AND touched=0")) {
            val d = a.localDate ?: continue
            val at = epochOf(LocalDate.parse(d), a.localMinutes)
            if (at != a.triggerAt) update(a.id, ContentValues().apply { put("trigger_at", at) })
        }
    }

    @Synchronized
    fun purgeOld() {
        val cutoff = System.currentTimeMillis() - 30L * 24 * 3600 * 1000
        writableDatabase.delete("alarms", "status!='pending' AND trigger_at<?", arrayOf(cutoff.toString()))
    }

    @Synchronized
    fun addHistory(a: AlarmRow, action: String) {
        writableDatabase.insert("history", null, ContentValues().apply {
            put("alarm_id", a.id); put("akey", a.key); put("source", a.source)
            put("source_id", a.sourceId); put("title", a.title); put("action", action)
            put("scheduled_at", a.triggerAt); put("at", System.currentTimeMillis())
            put("repeat_index", a.repeatIndex)
        })
    }

    @Synchronized
    fun drainHistory(): List<Map<String, Any?>> {
        val db = writableDatabase
        val out = ArrayList<Map<String, Any?>>()
        db.query("history", null, null, null, null, null, "id ASC").use { c ->
            while (c.moveToNext()) {
                out.add(
                    mapOf(
                        "alarmKey" to c.getString(c.getColumnIndexOrThrow("akey")),
                        "source" to c.getString(c.getColumnIndexOrThrow("source")),
                        "sourceId" to c.getLong(c.getColumnIndexOrThrow("source_id")),
                        "title" to c.getString(c.getColumnIndexOrThrow("title")),
                        "action" to c.getString(c.getColumnIndexOrThrow("action")),
                        "scheduledAt" to c.getLong(c.getColumnIndexOrThrow("scheduled_at")),
                        "at" to c.getLong(c.getColumnIndexOrThrow("at")),
                        "repeatIndex" to c.getInt(c.getColumnIndexOrThrow("repeat_index")),
                    )
                )
            }
        }
        db.delete("history", null, null)
        return out
    }
}
