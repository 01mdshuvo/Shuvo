import 'package:drift/drift.dart';
import 'package:geolocator/geolocator.dart';

import '../core/utils.dart';
import '../data/app_database.dart';
import '../platform/alarm_channel.dart';
import 'alarm_planner.dart';
import 'ops.dart';

/// Runs on app start and every resume: pulls alarm events from the native engine,
/// follows the phone if it moved (GPS mode), then re-plans alarms.
class AppSync {
  static Future<void> run(AppDatabase db) async {
    try {
      await syncHistory(db);
    } catch (_) {}
    try {
      await _location(db);
    } catch (_) {}
    await AlarmPlanner.rebuild(db);
  }

  static Future<void> syncHistory(AppDatabase db) async {
    final rows = await NativeAlarm.drainHistory();
    if (rows.isEmpty) return;
    DateTime ms(Object? v) => DateTime.fromMillisecondsSinceEpoch((v as num).toInt());
    await db.batch((b) {
      b.insertAll(db.alarmHistory, [
        for (final r in rows)
          AlarmHistoryCompanion.insert(
            alarmKey: r['alarmKey'] as String,
            source: r['source'] as String,
            sourceId: Value((r['sourceId'] as num).toInt()),
            title: r['title'] as String,
            action: r['action'] as String,
            scheduledAt: ms(r['scheduledAt']),
            occurredAt: ms(r['at']),
            repeatIndex: Value((r['repeatIndex'] as num).toInt()),
          ),
      ]);
    });
    // "Completed" pressed on an alarm = routine/prayer done for that day.
    for (final r in rows) {
      if (r['action'] != 'done') continue;
      final src = r['source'] as String;
      if (src != 'routine' && src != 'prayer') continue;
      await Ops.setCompletion(db, src, (r['sourceId'] as num).toInt(), ms(r['scheduledAt']));
    }
  }

  static Future<void> _location(AppDatabase db) async {
    final s = await db.select(db.userSettings).getSingleOrNull();
    if (s == null || !s.useGps) return;
    final perm = await Geolocator.checkPermission();
    if (perm != LocationPermission.whileInUse && perm != LocationPermission.always) return;
    final p = await Geolocator.getLastKnownPosition();
    if (p == null) return;
    final km = Geolocator.distanceBetween(s.latitude, s.longitude, p.latitude, p.longitude) / 1000;
    if (km < 25) return;
    await Ops.saveSettings(
      db,
      UserSettingsCompanion(
        latitude: Value(p.latitude),
        longitude: Value(p.longitude),
        locationName: Value('Detected (${p.latitude.toStringAsFixed(2)}, ${p.longitude.toStringAsFixed(2)})'),
      ),
    );
  }
}
