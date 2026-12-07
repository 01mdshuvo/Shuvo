import 'package:drift/drift.dart';
import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/app_database.dart';
import '../platform/alarm_channel.dart';

final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

final settingsProvider = StreamProvider<UserSetting>((ref) {
  final db = ref.watch(databaseProvider);
  return db.select(db.userSettings).watchSingle();
});

ThemeMode themeModeOf(String s) =>
    s == 'light' ? ThemeMode.light : (s == 'system' ? ThemeMode.system : ThemeMode.dark);

final routinesProvider = StreamProvider<List<Routine>>((ref) {
  final db = ref.watch(databaseProvider);
  return (db.select(db.routines)..orderBy([(r) => OrderingTerm.asc(r.startMinutes)])).watch();
});

final prayerSettingsProvider = StreamProvider<List<PrayerSetting>>((ref) {
  final db = ref.watch(databaseProvider);
  return (db.select(db.prayerSettings)..orderBy([(p) => OrderingTerm.asc(p.id)])).watch();
});

/// Completions of one day ('yyyy-MM-dd').
final completionsProvider = StreamProvider.family<List<CompletionEntry>, String>((ref, date) {
  final db = ref.watch(databaseProvider);
  return (db.select(db.completionHistory)..where((c) => c.date.equals(date))).watch();
});

/// Completions from a date onwards (reports).
final completionsSinceProvider = StreamProvider.family<List<CompletionEntry>, String>((ref, from) {
  final db = ref.watch(databaseProvider);
  return (db.select(db.completionHistory)..where((c) => c.date.isBiggerOrEqualValue(from))).watch();
});

/// Ticks every 30 s so "missed / upcoming" labels stay fresh.
final minuteProvider = StreamProvider<DateTime>(
    (ref) => Stream.periodic(const Duration(seconds: 30), (_) => DateTime.now()));

final engineStatusProvider = FutureProvider.autoDispose<Map<String, dynamic>>(
  (ref) => NativeAlarm.status(),
);
