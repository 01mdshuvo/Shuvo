import 'package:drift/drift.dart';

mixin Stamps on Table {
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
}

// Times are stored as minutes since midnight. Repeat days: bit0=Mon ... bit6=Sun.

/// 1. Single-row app + prayer-global settings.
class UserSettings extends Table with Stamps {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get userName => text().withDefault(const Constant(''))();
  IntColumn get wakeMinutes => integer().withDefault(const Constant(300))();
  IntColumn get sleepMinutes => integer().withDefault(const Constant(1320))(); // sleep target 22:00
  IntColumn get sleepGoalHours => integer().withDefault(const Constant(7))(); // minimum hours, warning below this
  IntColumn get weekStartDay => integer().withDefault(const Constant(6))(); // DateTime.weekday, 6 = Saturday
  BoolColumn get use24h => boolean().withDefault(const Constant(false))();
  TextColumn get themeMode => text().withDefault(const Constant('dark'))();
  IntColumn get snoozeMinutes => integer().withDefault(const Constant(5))();
  IntColumn get repeatIntervalMin => integer().withDefault(const Constant(5))();
  IntColumn get repeatCount => integer().withDefault(const Constant(5))(); // 0 = unlimited
  BoolColumn get vibrate => boolean().withDefault(const Constant(true))();
  TextColumn get soundUri => text().nullable()();
  TextColumn get prayerSoundUri => text().nullable()();
  BoolColumn get prayerVibrate => boolean().withDefault(const Constant(true))();
  TextColumn get calcMethod => text().withDefault(const Constant('karachi'))();
  TextColumn get asrMethod => text().withDefault(const Constant('hanafi'))();
  RealColumn get latitude => real().withDefault(const Constant(23.8103))();
  RealColumn get longitude => real().withDefault(const Constant(90.4125))();
  TextColumn get locationName => text().withDefault(const Constant('Dhaka, Bangladesh'))();
  BoolColumn get useGps => boolean().withDefault(const Constant(false))();
  // v2
  BoolColumn get setupDone => boolean().withDefault(const Constant(false))();
  IntColumn get officeStartMinutes => integer().withDefault(const Constant(540))();
  IntColumn get officeEndMinutes => integer().withDefault(const Constant(1260))();
  IntColumn get travelMinutes => integer().withDefault(const Constant(45))();
  BoolColumn get prayerAtOffice => boolean().withDefault(const Constant(true))();
}

/// 2. User routines. Prayers are NOT stored here, they come from prayer_settings.
class Routines extends Table with Stamps {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 100)();
  TextColumn get description => text().withDefault(const Constant(''))();
  TextColumn get category => text().withDefault(const Constant('personal'))();
  TextColumn get alertType => text().withDefault(const Constant('generic'))();
  TextColumn get customMessage => text().nullable()();
  IntColumn get startMinutes => integer()();
  IntColumn get endMinutes => integer().nullable()();
  IntColumn get repeatDays => integer().withDefault(const Constant(127))();
  DateTimeColumn get onDate => dateTime().nullable()(); // one-off routine created from Calendar
  BoolColumn get alarmEnabled => boolean().withDefault(const Constant(true))();
  IntColumn get repeatIntervalMin => integer().withDefault(const Constant(5))();
  IntColumn get repeatCount => integer().withDefault(const Constant(5))();
  TextColumn get soundUri => text().nullable()();
  BoolColumn get vibrate => boolean().withDefault(const Constant(true))();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))(); // false = paused
  TextColumn get skipDate => text().nullable()(); // 'yyyy-MM-dd' for "Skip today"
  // v2
  TextColumn get systemKey => text().nullable()(); // stable id of built-in routines (office, leave_home ...)
  BoolColumn get isBackground => boolean().withDefault(const Constant(false))(); // container/info item: no conflicts, not tracked
}

/// 3. One row per prayer: fajr, dhuhr, asr, maghrib, isha.
class PrayerSettings extends Table with Stamps {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get prayer => text().unique()();
  BoolColumn get alarmEnabled => boolean().withDefault(const Constant(true))();
  IntColumn get adjustMinutes => integer().withDefault(const Constant(0))();
  IntColumn get preReminderMin => integer().withDefault(const Constant(0))(); // 0, 5, 10, 15
}

/// 4. Cached calculated prayer times.
@DataClassName('PrayerTimeRow')
class PrayerTimeRows extends Table {
  @override
  String get tableName => 'prayer_times';
  IntColumn get id => integer().autoIncrement()();
  IntColumn get prayerSettingId =>
      integer().references(PrayerSettings, #id, onDelete: KeyAction.cascade)();
  TextColumn get date => text().withLength(min: 10, max: 10)();
  DateTimeColumn get time => dateTime()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  @override
  List<Set<Column>> get uniqueKeys => [
        {prayerSettingId, date}
      ];
}

/// 5. Reserved ledger. The native queue (alarm_queue.db) is the source of truth for scheduled alarms.
@DataClassName('AlarmEntry')
class Alarms extends Table with Stamps {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get alarmKey => text().unique()();
  TextColumn get source => text()();
  IntColumn get sourceId => integer().withDefault(const Constant(0))();
  DateTimeColumn get triggerAt => dateTime()();
  TextColumn get title => text()();
  TextColumn get message => text().withDefault(const Constant(''))();
  TextColumn get mode => text().withDefault(const Constant('alarm'))();
  IntColumn get repeatIntervalMin => integer().withDefault(const Constant(0))();
  IntColumn get repeatCount => integer().withDefault(const Constant(0))();
  TextColumn get status => text().withDefault(const Constant('scheduled'))();
}

/// 6.
class Tasks extends Table with Stamps {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get title => text().withLength(min: 1, max: 200)();
  TextColumn get description => text().withDefault(const Constant(''))();
  TextColumn get category => text().withDefault(const Constant('personal'))();
  DateTimeColumn get taskDate => dateTime()(); // the day the task belongs to
  DateTimeColumn get startAt => dateTime().nullable()();
  DateTimeColumn get deadline => dateTime().nullable()();
  TextColumn get priority => text().withDefault(const Constant('medium'))();
  IntColumn get reminderMinutes => integer().nullable()();
  TextColumn get status => text().withDefault(const Constant('pending'))();
  IntColumn get carryCount => integer().withDefault(const Constant(0))();
  DateTimeColumn get completedAt => dateTime().nullable()();
  IntColumn get routineId =>
      integer().nullable().references(Routines, #id, onDelete: KeyAction.setNull)();
}

/// 7.
class FoodReminders extends Table with Stamps {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  IntColumn get timeMinutes => integer()();
  IntColumn get repeatDays => integer().withDefault(const Constant(127))();
  BoolColumn get enabled => boolean().withDefault(const Constant(true))();
  TextColumn get soundUri => text().nullable()();
  TextColumn get message => text().withDefault(const Constant(''))();
  TextColumn get alertType => text().withDefault(const Constant('generic'))();
}

/// 8.
class WaterReminders extends Table with Stamps {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get intervalMinutes => integer().withDefault(const Constant(60))();
  IntColumn get startMinutes => integer().withDefault(const Constant(480))();
  IntColumn get endMinutes => integer().withDefault(const Constant(1320))();
  BoolColumn get enabled => boolean().withDefault(const Constant(true))();
  TextColumn get message => text().withDefault(const Constant(''))();
  TextColumn get soundUri => text().nullable()();
}

/// 9.
class GymRecords extends Table with Stamps {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get date => text().unique()();
  BoolColumn get done => boolean().withDefault(const Constant(false))();
  IntColumn get startMinutes => integer().nullable()();
  IntColumn get durationMin => integer().nullable()();
  TextColumn get notes => text().withDefault(const Constant(''))();
  IntColumn get routineId =>
      integer().nullable().references(Routines, #id, onDelete: KeyAction.setNull)();
}

/// 10.
class SleepRecords extends Table with Stamps {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get date => text().unique()(); // date of waking up
  DateTimeColumn get sleepAt => dateTime()();
  DateTimeColumn get wakeAt => dateTime()();
  IntColumn get durationMin => integer()();
  IntColumn get quality => integer().nullable()();
}

/// 11. itemType: routine | prayer | food | water | task | gym
@DataClassName('CompletionEntry')
class CompletionHistory extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get itemType => text()();
  IntColumn get itemId => integer().withDefault(const Constant(0))();
  TextColumn get date => text()();
  IntColumn get slot => integer().withDefault(const Constant(0))(); // water: nth glass
  TextColumn get status => text().withDefault(const Constant('done'))(); // done | skipped | missed
  IntColumn get value => integer().nullable()();
  DateTimeColumn get completedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  @override
  List<Set<Column>> get uniqueKeys => [
        {itemType, itemId, date, slot}
      ];
}

/// 12. Filled from the native engine's history queue.
@DataClassName('AlarmHistoryEntry')
class AlarmHistory extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get alarmId =>
      integer().nullable().references(Alarms, #id, onDelete: KeyAction.setNull)();
  TextColumn get alarmKey => text()();
  TextColumn get source => text()();
  IntColumn get sourceId => integer().withDefault(const Constant(0))();
  TextColumn get title => text()();
  TextColumn get action => text()(); // fired | stopped | snoozed | done | missed
  DateTimeColumn get scheduledAt => dateTime()();
  DateTimeColumn get occurredAt => dateTime()();
  IntColumn get repeatIndex => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}
