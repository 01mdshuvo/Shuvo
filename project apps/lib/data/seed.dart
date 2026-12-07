import 'package:drift/drift.dart';

import '../core/alert_messages.dart';
import 'app_database.dart';
import 'enums.dart';

class DefaultRoutine {
  final String key, name;
  final int start;
  final int? end;
  final RoutineCategory cat;
  final String type;
  final bool alarm, background;
  final String? message;
  const DefaultRoutine(
    this.key,
    this.name,
    this.start, {
    this.end,
    this.cat = RoutineCategory.personal,
    this.type = 'generic',
    this.alarm = true,
    this.background = false,
    this.message,
  });
}

/// The user's final daily schedule. Prayers are NOT here: they are calculated every day.
/// Times are minutes since midnight. Everything is editable in the app.
const kDefaultRoutines = <DefaultRoutine>[
  DefaultRoutine('wake', 'Wake Up', 300, end: 315, cat: RoutineCategory.sleep, type: 'wake'),
  DefaultRoutine('freshen', 'Freshen Up', 315, end: 330),
  DefaultRoutine('biz', 'Personal Business Work', 330, end: 360, cat: RoutineCategory.business, type: 'business'),
  DefaultRoutine('gym', 'Gym', 360, end: 420, cat: RoutineCategory.gym, type: 'gym'),
  DefaultRoutine('shower', 'Shower and Get Ready', 420, end: 450),
  DefaultRoutine('breakfast', 'Breakfast', 450, end: 480, cat: RoutineCategory.food, type: 'breakfast'),
  DefaultRoutine('office_prep', 'Office Preparation', 480, end: 495, cat: RoutineCategory.office),
  DefaultRoutine('leave_home', 'Leave Home', 495, end: 540, cat: RoutineCategory.office,
      message: 'অফিসের জন্য বের হওয়ার সময় হয়েছে।'),
  DefaultRoutine('office', 'Office Start', 540,
      end: 1260, cat: RoutineCategory.office, background: true, message: 'অফিস শুরু হয়েছে। আজকের কাজে মন দাও।'),
  DefaultRoutine('lunch', 'Lunch', 780, end: 810, cat: RoutineCategory.food, type: 'lunch'),
  DefaultRoutine('leave_office', 'Leave Office', 1260, end: 1305, cat: RoutineCategory.office,
      message: 'অফিস থেকে বের হওয়ার সময় হয়েছে।'),
  DefaultRoutine('arrive_home', 'Arrive Home', 1305,
      cat: RoutineCategory.personal, alarm: false, background: true),
  DefaultRoutine('dinner_wife', 'Dinner and Wife Time', 1305,
      end: 1320, cat: RoutineCategory.wife, type: 'dinner',
      message: 'ডিনার আর স্ত্রীর সাথে সময় কাটানোর সময় হয়েছে।'),
  DefaultRoutine('sleep_target', 'Sleep Target', 1320, cat: RoutineCategory.sleep, type: 'sleep'),
];

RoutinesCompanion _companion(DefaultRoutine d) => RoutinesCompanion.insert(
      name: d.name,
      startMinutes: d.start,
      endMinutes: Value(d.end),
      category: Value(d.cat.name),
      alertType: Value(d.type),
      customMessage: Value(d.message),
      alarmEnabled: Value(d.alarm),
      isBackground: Value(d.background),
      systemKey: Value(d.key),
      repeatIntervalMin: const Value(5),
      repeatCount: const Value(5),
    );

/// Inserts only routines that are missing (matched by system key or name).
/// Existing routines are never modified.
Future<int> addMissingDefaults(AppDatabase db) async {
  final existing = await db.select(db.routines).get();
  final keys = existing.map((r) => r.systemKey).whereType<String>().toSet();
  final names = existing.map((r) => r.name.toLowerCase()).toSet();
  final missing = kDefaultRoutines
      .where((d) => !keys.contains(d.key) && !names.contains(d.name.toLowerCase()))
      .toList();
  if (missing.isEmpty) return 0;
  await db.batch((b) => b.insertAll(db.routines, missing.map(_companion).toList()));
  return missing.length;
}

/// First install only (called from onCreate). Never runs on update.
Future<void> seedDefaults(AppDatabase db) async {
  await db.into(db.userSettings).insert(UserSettingsCompanion.insert());

  await db.batch((b) {
    b.insertAll(db.prayerSettings, [
      for (final p in const ['fajr', 'dhuhr', 'asr', 'maghrib', 'isha'])
        PrayerSettingsCompanion.insert(prayer: p),
    ]);
    // Meals are already routines (they own the alarms), so the Food module starts disabled
    // and nothing rings twice. Turn on any of these if you want extra reminders.
    b.insertAll(db.foodReminders, [
      FoodRemindersCompanion.insert(
          name: 'Breakfast', timeMinutes: 450, enabled: const Value(false),
          message: Value(alertMessage('breakfast')), alertType: const Value('breakfast')),
      FoodRemindersCompanion.insert(
          name: 'Lunch', timeMinutes: 780, enabled: const Value(false),
          message: Value(alertMessage('lunch')), alertType: const Value('lunch')),
      FoodRemindersCompanion.insert(
          name: 'Afternoon Snack', timeMinutes: 1020, enabled: const Value(false),
          message: Value(alertMessage('snack')), alertType: const Value('snack')),
      FoodRemindersCompanion.insert(
          name: 'Dinner', timeMinutes: 1305, enabled: const Value(false),
          message: Value(alertMessage('dinner')), alertType: const Value('dinner')),
    ]);
    b.insert(db.waterReminders,
        WaterRemindersCompanion.insert(enabled: const Value(false), message: Value(alertMessage('water'))));
  });
  await addMissingDefaults(db);
}
