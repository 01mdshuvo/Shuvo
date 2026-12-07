import 'package:drift/drift.dart';

import '../core/utils.dart';
import '../data/app_database.dart';
import 'alarm_planner.dart';

/// All writes go through here. Anything that changes alarms ends with a rebuild.
class Ops {
  static Future<void> saveSettings(AppDatabase db, UserSettingsCompanion c, {bool replan = false}) async {
    await db.update(db.userSettings).write(c.copyWith(updatedAt: Value(DateTime.now())));
    if (replan) await AlarmPlanner.rebuild(db);
  }

  // ---- completion tracking -------------------------------------------------
  static Future<void> setCompletion(AppDatabase db, String type, int id, DateTime day,
      {String status = 'done'}) async {
    await db.into(db.completionHistory).insert(
          CompletionHistoryCompanion.insert(
              itemType: type, date: ymd(day), itemId: Value(id), status: Value(status)),
          mode: InsertMode.insertOrReplace,
        );
  }

  static Future<void> clearCompletion(AppDatabase db, String type, int id, DateTime day) async {
    await (db.delete(db.completionHistory)
          ..where((c) => c.itemType.equals(type) & c.itemId.equals(id) & c.date.equals(ymd(day))))
        .go();
  }

  static Future<void> toggleDone(AppDatabase db, String type, int id, DateTime day, bool makeDone) =>
      makeDone ? setCompletion(db, type, id, day) : clearCompletion(db, type, id, day);

  // ---- routines ---------------------------------------------------------------
  static Future<int> insertRoutine(AppDatabase db, RoutinesCompanion c) async {
    final id = await db.into(db.routines).insert(c);
    await AlarmPlanner.rebuild(db);
    return id;
  }

  static Future<void> updateRoutine(AppDatabase db, int id, RoutinesCompanion c) async {
    await (db.update(db.routines)..where((r) => r.id.equals(id)))
        .write(c.copyWith(updatedAt: Value(DateTime.now())));
    await AlarmPlanner.rebuild(db);
  }

  static Future<void> deleteRoutine(AppDatabase db, int id) async {
    await (db.delete(db.routines)..where((r) => r.id.equals(id))).go();
    await AlarmPlanner.rebuild(db);
  }

  static Future<void> duplicateRoutine(AppDatabase db, Routine r) async {
    await insertRoutine(
      db,
      RoutinesCompanion.insert(
        name: '${r.name} (copy)',
        startMinutes: r.startMinutes,
        description: Value(r.description),
        category: Value(r.category),
        alertType: Value(r.alertType),
        customMessage: Value(r.customMessage),
        endMinutes: Value(r.endMinutes),
        repeatDays: Value(r.repeatDays),
        onDate: Value(r.onDate),
        alarmEnabled: Value(r.alarmEnabled),
        repeatIntervalMin: Value(r.repeatIntervalMin),
        repeatCount: Value(r.repeatCount),
        soundUri: Value(r.soundUri),
        vibrate: Value(r.vibrate),
      ),
    );
  }

  static Future<void> setPaused(AppDatabase db, int id, bool paused) =>
      updateRoutine(db, id, RoutinesCompanion(isActive: Value(!paused)));

  static Future<void> setRoutineAlarm(AppDatabase db, int id, bool on) =>
      updateRoutine(db, id, RoutinesCompanion(alarmEnabled: Value(on)));

  static Future<void> skipToday(AppDatabase db, int id, DateTime day, bool skip) async {
    if (skip) {
      await setCompletion(db, 'routine', id, day, status: 'skipped');
    } else {
      await clearCompletion(db, 'routine', id, day);
    }
    await updateRoutine(db, id, RoutinesCompanion(skipDate: Value<String?>(skip ? ymd(day) : null)));
  }

  // ---- prayers --------------------------------------------------------------------
  static Future<void> setPrayerAlarm(AppDatabase db, int id, bool on) async {
    await (db.update(db.prayerSettings)..where((p) => p.id.equals(id)))
        .write(PrayerSettingsCompanion(alarmEnabled: Value(on), updatedAt: Value(DateTime.now())));
    await AlarmPlanner.rebuild(db);
  }

  static Future<void> adjustPrayer(AppDatabase db, PrayerSetting p, int delta) async {
    await (db.update(db.prayerSettings)..where((x) => x.id.equals(p.id))).write(
        PrayerSettingsCompanion(
            adjustMinutes: Value((p.adjustMinutes + delta).clamp(-30, 30).toInt()), updatedAt: Value(DateTime.now())));
    await AlarmPlanner.rebuild(db);
  }

  static Future<void> setPreReminder(AppDatabase db, int minutes) async {
    await db.update(db.prayerSettings).write(
        PrayerSettingsCompanion(preReminderMin: Value(minutes), updatedAt: Value(DateTime.now())));
    await AlarmPlanner.rebuild(db);
  }
}
