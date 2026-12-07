import 'package:flutter/services.dart';

import '../core/utils.dart';

/// One alarm handed to the native engine. [key] makes it idempotent:
/// sending the same alarm twice never creates a duplicate.
class AlarmSpec {
  final String source; // routine | prayer | food | water | task | sleep | test
  final int sourceId;
  final String slot; // wall-clock: minutes of day, prayers: 'fajr', 'fajr-pre'
  final DateTime triggerAt;
  final String title;
  final String message;
  final String mode; // alarm = rings + repeats, notify = single notification
  final int repeatIntervalMin; // 0 = no repeat
  final int repeatCount; // 0 = unlimited (only used when interval > 0)
  final int snoozeMin;
  final String? soundUri;
  final bool vibrate;
  final bool highPriority;
  final bool wallClock; // true: follows local clock when timezone changes
  final int recurMask; // native engine creates the next occurrence itself

  const AlarmSpec({
    required this.source,
    required this.sourceId,
    required this.slot,
    required this.triggerAt,
    required this.title,
    required this.message,
    this.mode = 'alarm',
    this.repeatIntervalMin = 0,
    this.repeatCount = 0,
    this.snoozeMin = 5,
    this.soundUri,
    this.vibrate = true,
    this.highPriority = true,
    this.wallClock = true,
    this.recurMask = 0,
  });

  String get key => '$source|$sourceId|$slot|${ymd(triggerAt)}';

  Map<String, dynamic> toMap() => {
        'key': key,
        'source': source,
        'sourceId': sourceId,
        'slot': slot,
        'triggerAt': triggerAt.millisecondsSinceEpoch,
        'title': title,
        'message': message,
        'mode': mode,
        'repeatInterval': repeatIntervalMin,
        'repeatCount': repeatCount,
        'snoozeMin': snoozeMin,
        'soundUri': soundUri,
        'vibrate': vibrate,
        'highPriority': highPriority,
        'wallClock': wallClock,
        'localDate': ymd(triggerAt),
        'localMinutes': triggerAt.hour * 60 + triggerAt.minute,
        'recurMask': recurMask,
      };
}

class NativeAlarm {
  static const _ch = MethodChannel('lifepilot/alarm');

  static Future<int> upsert(List<AlarmSpec> list) async {
    if (list.isEmpty) return 0;
    final n = await _ch.invokeMethod<int>('upsertAlarms', {
      'alarms': [for (final a in list) a.toMap()],
    });
    return n ?? 0;
  }

  /// Removes pending alarms of a source. [sourceId] null = all of that source.
  static Future<void> cancelSource(String source, [int? sourceId]) async {
    await _ch.invokeMethod('cancelSource', {'source': source, 'sourceId': sourceId ?? -1});
  }

  static Future<void> cancelAll() async {
    await _ch.invokeMethod('cancelAll');
  }

  static Future<Map<String, dynamic>> status() async {
    final m = await _ch.invokeMapMethod<String, dynamic>('getStatus');
    return m ?? <String, dynamic>{};
  }

  static Future<List<Map<String, dynamic>>> ringing() async {
    final l = await _ch.invokeListMethod<dynamic>('getRinging') ?? [];
    return [for (final e in l) Map<String, dynamic>.from(e as Map)];
  }

  /// action: stop | snooze | done
  static Future<bool> action(int id, String action) async =>
      (await _ch.invokeMethod<bool>('alarmAction', {'id': id, 'action': action})) ?? false;

  static Future<List<Map<String, dynamic>>> drainHistory() async {
    final l = await _ch.invokeListMethod<dynamic>('drainHistory') ?? [];
    return [for (final e in l) Map<String, dynamic>.from(e as Map)];
  }

  /// True once after reboot / time change, so Dart can top up the schedule.
  static Future<bool> consumeRefillFlag() async =>
      (await _ch.invokeMethod<bool>('consumeRefillFlag')) ?? false;

  static Future<void> openExactAlarmSettings() async => _ch.invokeMethod('openExactAlarmSettings');
  static Future<void> openBatterySettings() async => _ch.invokeMethod('openBatterySettings');
  static Future<void> openNotificationSettings() async => _ch.invokeMethod('openNotificationSettings');

  /// Rings in [seconds], then repeats every minute, twice, so repeat logic can be checked.
  static Future<void> scheduleTest({int seconds = 10}) async {
    final at = DateTime.now().add(Duration(seconds: seconds));
    await upsert([
      AlarmSpec(
        source: 'test',
        sourceId: 0,
        slot: '${at.millisecondsSinceEpoch}',
        triggerAt: at,
        title: 'টেস্ট অ্যালার্ম',
        message: 'LifePilot-এর অ্যালার্ম ঠিকমতো কাজ করছে।',
        repeatIntervalMin: 1,
        repeatCount: 2,
        wallClock: false,
      ),
    ]);
  }
}
