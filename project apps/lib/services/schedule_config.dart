import 'package:drift/drift.dart';

import '../data/app_database.dart';

Future<void> _move(AppDatabase db, String key, {int? start, int? end}) async {
  int c(int v) => v.clamp(0, 1439).toInt();
  await (db.update(db.routines)..where((r) => r.systemKey.equals(key))).write(RoutinesCompanion(
    startMinutes: start == null ? const Value.absent() : Value(c(start)),
    endMinutes: end == null ? const Value<int?>.absent() : Value<int?>(c(end)),
    updatedAt: Value(DateTime.now()),
  ));
}

/// Moves only the built-in routines whose inputs actually changed in the wizard,
/// so manual edits made later in the app are not overwritten.
Future<void> applyScheduleConfig(AppDatabase db, UserSetting old, UserSetting cur) async {
  final os = cur.officeStartMinutes, oe = cur.officeEndMinutes, tr = cur.travelMinutes;
  if (old.officeStartMinutes != os || old.travelMinutes != tr) {
    await _move(db, 'leave_home', start: os - tr, end: os);
    await _move(db, 'office', start: os);
  }
  if (old.officeEndMinutes != oe || old.travelMinutes != tr || old.sleepMinutes != cur.sleepMinutes) {
    final home = oe + tr;
    await _move(db, 'office', end: oe);
    await _move(db, 'leave_office', start: oe, end: home);
    await _move(db, 'arrive_home', start: home);
    await _move(db, 'dinner_wife', start: home, end: cur.sleepMinutes > home ? cur.sleepMinutes : home + 15);
  }
  if (old.wakeMinutes != cur.wakeMinutes) {
    await _move(db, 'wake', start: cur.wakeMinutes, end: cur.wakeMinutes + 15);
  }
  if (old.sleepMinutes != cur.sleepMinutes) {
    await _move(db, 'sleep_target', start: cur.sleepMinutes);
  }
}
