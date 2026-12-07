import '../core/alert_messages.dart';
import '../core/prayer_calc.dart';
import '../core/utils.dart';
import '../data/app_database.dart';
import '../platform/alarm_channel.dart';
import 'schedule_view.dart';

/// Turns routines + prayer times + food/water reminders into native alarms for the next
/// [horizonDays] days. Safe to run any time: alarms have unique keys, so nothing is duplicated.
/// It replaces only untouched future alarms; snoozed or already-fired ones are never reset.
class AlarmPlanner {
  static const horizonDays = 45;
  static bool _running = false;
  static bool _dirty = false;

  static Future<void> rebuild(AppDatabase db) async {
    if (_running) {
      _dirty = true;
      return;
    }
    _running = true;
    try {
      do {
        _dirty = false;
        await _build(db);
      } while (_dirty);
    } finally {
      _running = false;
    }
  }

  static Future<void> _build(AppDatabase db) async {
    final s = await db.select(db.userSettings).getSingleOrNull();
    if (s == null) return;
    final routines = await db.select(db.routines).get();
    final ps = await db.select(db.prayerSettings).get();
    final foods = await db.select(db.foodReminders).get();
    final waters = await db.select(db.waterReminders).get();
    final now = DateTime.now();
    final specs = <AlarmSpec>[];

    DateTime day(int i) => DateTime(now.year, now.month, now.day + i);

    // Routines. Only the LAST occurrence carries recurMask, so the native engine can keep
    // extending the chain by itself even if the app is never opened again.
    for (final r in routines) {
      if (!r.isActive || !r.alarmEnabled) continue;
      final days = <DateTime>[];
      for (var i = 0; i < horizonDays; i++) {
        final d = day(i);
        if (!appliesOn(r, d) || r.skipDate == ymd(d)) continue;
        if (!atMinutes(d, r.startMinutes).isAfter(now)) continue;
        days.add(d);
      }
      for (var i = 0; i < days.length; i++) {
        specs.add(AlarmSpec(
          source: 'routine',
          sourceId: r.id,
          slot: '${r.startMinutes}',
          triggerAt: atMinutes(days[i], r.startMinutes),
          title: r.name,
          message: alertMessage(r.alertType, custom: r.customMessage),
          repeatIntervalMin: r.repeatIntervalMin,
          repeatCount: r.repeatCount,
          snoozeMin: s.snoozeMinutes,
          soundUri: r.soundUri,
          vibrate: r.vibrate,
          recurMask: (i == days.length - 1 && r.onDate == null) ? r.repeatDays : 0,
        ));
      }
    }

    // Prayers: recalculated for every day from location + method + manual adjustment.
    for (var i = 0; i < horizonDays; i++) {
      final d = day(i);
      final times = prayersFor(s, ps, d);
      for (final p in ps) {
        if (!p.alarmEnabled) continue;
        final at = times.of(p.prayer);
        final bn = kPrayerBn[p.prayer] ?? p.prayer;
        if (p.preReminderMin > 0) {
          final pre = at.subtract(Duration(minutes: p.preReminderMin));
          if (pre.isAfter(now)) {
            specs.add(AlarmSpec(
              source: 'prayer',
              sourceId: p.id,
              slot: '${p.prayer}-pre',
              triggerAt: pre,
              title: '$bn: ${p.preReminderMin} মিনিট বাকি',
              message: 'নামাজের প্রস্তুতি নাও।',
              mode: 'notify',
              wallClock: false,
              highPriority: false,
            ));
          }
        }
        if (at.isAfter(now)) {
          specs.add(AlarmSpec(
            source: 'prayer',
            sourceId: p.id,
            slot: p.prayer,
            triggerAt: at,
            title: bn,
            message: alertMessage('prayer'),
            repeatIntervalMin: s.repeatIntervalMin,
            repeatCount: s.repeatCount,
            snoozeMin: s.snoozeMinutes,
            soundUri: s.prayerSoundUri,
            vibrate: s.prayerVibrate,
            wallClock: false,
          ));
        }
      }
    }

    // Food and water (optional modules, disabled by default).
    for (final f in foods) {
      if (!f.enabled) continue;
      for (var i = 0; i < horizonDays; i++) {
        final d = day(i);
        final at = atMinutes(d, f.timeMinutes);
        if (!runsOn(f.repeatDays, d) || !at.isAfter(now)) continue;
        specs.add(AlarmSpec(
          source: 'food',
          sourceId: f.id,
          slot: '${f.timeMinutes}',
          triggerAt: at,
          title: f.name,
          message: alertMessage(f.alertType, custom: f.message),
          repeatIntervalMin: s.repeatIntervalMin,
          repeatCount: s.repeatCount,
          snoozeMin: s.snoozeMinutes,
          soundUri: f.soundUri,
          vibrate: s.vibrate,
        ));
      }
    }
    for (final w in waters) {
      if (!w.enabled || w.intervalMinutes < 5) continue;
      for (var i = 0; i < horizonDays; i++) {
        final d = day(i);
        for (var m = w.startMinutes; m <= w.endMinutes; m += w.intervalMinutes) {
          final at = atMinutes(d, m);
          if (!at.isAfter(now)) continue;
          specs.add(AlarmSpec(
            source: 'water',
            sourceId: w.id,
            slot: '$m',
            triggerAt: at,
            title: 'পানি পান',
            message: alertMessage('water', custom: w.message),
            mode: 'notify',
            highPriority: false,
          ));
        }
      }
    }

    for (final src in const ['routine', 'prayer', 'food', 'water']) {
      await NativeAlarm.cancelSource(src);
    }
    for (var i = 0; i < specs.length; i += 250) {
      await NativeAlarm.upsert(specs.sublist(i, i + 250 > specs.length ? specs.length : i + 250));
    }
  }
}
